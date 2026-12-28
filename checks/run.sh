#!/usr/bin/env bash
# Checks this checkout against other programs. docs/checks.md says what for.
#
#   checks/run.sh                    all checks, on Pharo 14
#   PHARO=130 checks/run.sh h2spec   one of them, on Pharo 13
#
# The checks: hpack h2spec peers nginx random hostile timing memory
# and sites, which needs the Internet and runs only when it is named
#
# It downloads the newest image and VM of that Pharo. To use others:
#
#   HTTP2_IMAGE=some.image HTTP2_VM=/path/to/pharo checks/run.sh
#
# The image is copied and not changed. EXCHANGES, CONNECTIONS and REQUESTS are how
# many the checks random, hostile and memory make, SEED begins their random numbers.
#
# Needs curl with HTTP/2, git, openssl, unzip and uv (https://docs.astral.sh/uv/), and
# docker for nginx. Downloads are kept in ~/.cache/pharo-http2 (or $HTTP2_CACHE).
# Everything else is in a temporary directory, which is removed at the end with all
# processes. Every server listens on this machine only.
set -euo pipefail

HPACK_CASES=8a1406e7d14bfcb6c046021f13cc15cfb162726d
H2SPEC=2.6.0
H2SPEC_SHA256_darwin=981cb9f90a6f5e36300063022bd4eb7438d3dcf66d63a146a8541359697d1601
H2SPEC_SHA256_linux=157ee0de702e01ad40e752dbf074b366027e550c8e7504f9450da2809e279318
NGINX=nginx:1.31.11-alpine@sha256:25a0ee122bb000ec1286aa01f6dd34c8e01fb1a2c730e723398c513093cdc2c8

checks=${*:-hpack h2spec peers nginx random hostile timing memory}
pharo=${PHARO:-140}
exchanges=${EXCHANGES:-10000}
connections=${CONNECTIONS:-50000}
requests=${REQUESTS:-100000}
seed=${SEED:-1}

here=$(cd "$(dirname "$0")" && pwd)
checkout=$(dirname "$here")
cache=${HTTP2_CACHE:-$HOME/.cache/pharo-http2}
mkdir -p "$cache"
cache=$(cd "$cache" && pwd)
work=$(mktemp -d "${TMPDIR:-/tmp}/pharo-http2.XXXXXX")
pids=''
container=''

# --- Processes

stop() {
	status=$?
	trap - EXIT
	end_all
	if [ $status -eq 0 ]; then
		rm -rf "$work"
	else
		show_logs >&2
		echo "Failed. The logs are in $work" >&2
	fi
	exit $status
}
trap stop EXIT
trap 'exit 130' INT
trap 'exit 143' TERM

# What the servers of the check have said. In CI nobody can look into the directory.
show_logs() {
	local log
	for log in pharo python hostile; do
		[ -s "$work/$log.log" ] || continue
		echo "--- $log.log"
		tail -40 "$work/$log.log"
	done
}

# Asks a process to stop, and makes it after two seconds.
end() {
	kill "$1" 2>/dev/null || return 0
	for _ in $(seq 20); do
		kill -0 "$1" 2>/dev/null || break
		sleep 0.1
	done
	kill -KILL "$1" 2>/dev/null || true
	wait "$1" 2>/dev/null || true
}

end_all() {
	for pid in $pids; do end "$pid"; done
	pids=''
	[ -z "$container" ] || docker stop "$container" >/dev/null || true
	container=''
}

# Runs a command for at most so many seconds, and shows what it says.
within() {
	local seconds=$1 pid
	shift
	"$@" >"$work/command.log" 2>&1 &
	pid=$!
	pids="$pids $pid"
	for _ in $(seq $((seconds * 5))); do
		kill -0 "$pid" 2>/dev/null || break
		sleep 0.2
	done
	if kill -0 "$pid" 2>/dev/null; then
		cat "$work/command.log"
		echo "Stopped after $seconds seconds: $*" >&2
		return 1
	fi
	if ! wait "$pid"; then
		cat "$work/command.log"
		echo "Failed: $*" >&2
		return 1
	fi
	cat "$work/command.log"
}

# Starts a server and waits until it says where it listens. Sets plain, tls, whole, zinc
# and server_pid from a line such as "listening plain=1 tls=2".
serve() {
	local log=$work/$1.log line=
	shift
	plain='' tls='' whole='' zinc=''
	"$@" >"$log" 2>&1 &
	server_pid=$!
	pids="$pids $server_pid"
	for _ in $(seq 600); do
		line=$(sed -n 's/^listening //p' "$log")
		[ -z "$line" ] || break
		kill -0 "$server_pid" 2>/dev/null || break
		sleep 0.1
	done
	if [ -z "$line" ]; then
		cat "$log" >&2
		echo "The server does not listen: $*" >&2
		return 1
	fi
	for pair in $line; do
		case $pair in
			plain=*) plain=${pair#plain=} ;;
			tls=*) tls=${pair#tls=} ;;
			whole=*) whole=${pair#whole=} ;;
			zinc=*) zinc=${pair#zinc=} ;;
		esac
	done
}

# A server that has ended on its own is a failure too.
serves_still() {
	kill -0 "$server_pid" 2>/dev/null || {
		echo "The server has ended on its own" >&2
		return 1
	}
}

# --- What it needs

checksum() {
	if command -v sha256sum >/dev/null; then sha256sum "$1"; else shasum -a 256 "$1"; fi | cut -d' ' -f1
}

prepare_pharo() {
	if [ -n "${HTTP2_IMAGE:-}" ]; then
		vm=${HTTP2_VM:?HTTP2_VM is the VM for HTTP2_IMAGE}
		vm=$(cd "$(dirname "$vm")" && pwd)/$(basename "$vm")
		cp "$HTTP2_IMAGE" "$work/image/pharo.image"
		cp "${HTTP2_IMAGE%.image}.changes" "$work/image/pharo.changes"
		cp "$(dirname "$HTTP2_IMAGE")"/*.sources "$work/image/"
	else
		curl -fsSL --retry 3 -o "$work/image.zip" "https://files.pharo.org/image/$pharo/latest-64.zip"
		curl -fsSL --retry 3 -o "$work/vm.zip" \
			"https://files.pharo.org/get-files/$pharo/pharo-vm-$(uname -s)-$(uname -m)-stable.zip"
		unzip -q "$work/image.zip" -d "$work/image"
		unzip -q "$work/vm.zip" -d "$work/vm"
		mv "$work"/image/*.image "$work/image/pharo.image"
		mv "$work"/image/*.changes "$work/image/pharo.changes"
		case $(uname -s) in
			Darwin) vm=$work/vm/Pharo.app/Contents/MacOS/Pharo ;;
			*) vm=$work/vm/pharo ;;
		esac
	fi
	# An eval that ends with --save would keep what the image does at that moment.
	within 600 "$vm" --headless "$work/image/pharo.image" eval --save "Metacello new
		baseline: 'HTTP2';
		repository: 'tonel://$checkout/src';
		onConflictUseIncoming;
		load: 'checks'.
		SystemVersion current asString" >"$work/load.log" || {
		tail -60 "$work/load.log" >&2
		return 1
	}
	echo "Loaded into $(tail -1 "$work/load.log" | tr -d "'")"
}

# The client and the server are two processes. Each has a copy of the image.
image_for() {
	[ -d "$work/$1" ] || cp -R "$work/image" "$work/$1"
	echo "$work/$1/pharo.image"
}

# Runs an expression for at most so many seconds, and shows what it answers. An error in
# it is a failure.
client() {
	within "$1" "$vm" --headless "$(image_for client)" eval "($2) asString trimBoth" | sed "s/^'//; s/'\$//"
}

serve_pharo() {
	serve pharo "$vm" --headless "$(image_for server)" eval \
		"H2CheckServer runWithCertificate: '$work/certificate/server.pem' key: '$work/certificate/server.key'"
}

prepare_certificate() {
	mkdir "$work/certificate"
	openssl req -x509 -newkey rsa:2048 -nodes -days 2 -subj /CN=localhost \
		-addext 'subjectAltName=DNS:localhost,IP:127.0.0.1' \
		-keyout "$work/certificate/server.key" -out "$work/certificate/server.pem" 2>"$work/openssl.log"
	chmod 644 "$work/certificate/server.key" # The nginx of the container has another user.
	certificate=$work/certificate/server.pem
}

# Only for the background: it takes the place of the shell that runs it.
python() {
	local script=$1
	shift
	exec uv run --quiet --script "$here/$script" "$@"
}

# --- The checks

check_hpack() {
	local cases=$cache/hpack-test-case-$HPACK_CASES
	if [ ! -d "$cases" ]; then
		git init -q "$work/cases"
		git -C "$work/cases" fetch -q --depth 1 https://github.com/http2jp/hpack-test-case "$HPACK_CASES"
		git -C "$work/cases" checkout -q FETCH_HEAD
		mv "$work/cases" "$cases"
	fi
	client 600 "(HPACKStories in: '$cases' asFileReference) checkDecoder"
	client 300 "((HPACKStories in: '$cases' asFileReference) writeEncodedTo: '$work/encoded' asFileReference) asString , ' blocks written'"
	within 300 python hpack_read.py "$work/encoded"
}

check_h2spec() {
	local system=linux sum=$H2SPEC_SHA256_linux h2spec=$cache/h2spec-$H2SPEC
	[ "$(uname -s)" = Linux ] || system=darwin sum=$H2SPEC_SHA256_darwin
	if [ ! -x "$h2spec" ]; then
		curl -fsSL --retry 3 -o "$work/h2spec.tar.gz" \
			"https://github.com/summerwind/h2spec/releases/download/v$H2SPEC/h2spec_${system}_amd64.tar.gz"
		[ "$(checksum "$work/h2spec.tar.gz")" = "$sum" ] || { echo "This is not the h2spec expected" >&2; return 1; }
		mkdir "$work/h2spec"
		tar -xzf "$work/h2spec.tar.gz" -C "$work/h2spec"
		mv "$work/h2spec/h2spec" "$h2spec"
	fi
	serve_pharo
	h2spec_with "without TLS" "$h2spec" -h localhost -p "$plain" --strict
	h2spec_with "with TLS" "$h2spec" -h localhost -p "$tls" --strict --tls --insecure
	serves_still
}

# Shows the last line, or everything when a case failed. All 147 cases have to run.
h2spec_with() {
	local name=$1
	shift
	within 300 "$@" >"$work/h2spec.log" || { cat "$work/h2spec.log"; return 1; }
	echo "h2spec $name: $(grep ' tests, ' "$work/h2spec.log")"
	grep -q '^147 tests, 147 passed, 0 skipped, 0 failed' "$work/h2spec.log"
}

check_peers() {
	serve_pharo
	check_curl "http://localhost:$plain" --http2-prior-knowledge
	check_curl "https://localhost:$tls" --http2 --cacert "$certificate"
	within 120 python httpx_client.py "$plain" "$tls" "$certificate"
	serves_still
}

check_curl() {
	local url=$1 version
	shift
	head -c 5000000 /dev/urandom >"$work/sent"
	version=$(curl -fsS --max-time 60 "$@" --data-binary "@$work/sent" -o "$work/received" -w '%{http_version}' "$url/echo")
	cmp "$work/sent" "$work/received"
	[ "$version" = 2 ] || { echo "curl spoke HTTP/$version" >&2; return 1; }
	echo "$(curl --version | sed -n '1s/^\(curl [^ ]*\).*\(nghttp2[^ ]*\).*/\1 with \2/p'), ${url%%:*}: 5 MB in both directions"
}

check_nginx() {
	local plain_port tls_port old_port
	container=$(docker run -d --rm \
		-p 127.0.0.1::8080 -p 127.0.0.1::8443 -p 127.0.0.1::8444 \
		-v "$here/nginx.conf:/etc/nginx/nginx.conf:ro" -v "$work/certificate:/certificate:ro" "$NGINX")
	port_of() { docker port "$container" "$1" | sed -n '1s/.*://p'; }
	plain_port=$(port_of 8080) tls_port=$(port_of 8443) old_port=$(port_of 8444)
	for _ in $(seq 100); do
		curl -fsS --http2-prior-knowledge -o /dev/null "http://localhost:$plain_port/hello" 2>/dev/null && break
		sleep 0.1
	done
	client 300 "(H2NginxCheck authorities: '$certificate')
		check: 'http://localhost:$plain_port';
		check: 'https://localhost:$tls_port';
		checkWithoutHTTP2: 'https://localhost:$old_port';
		report"
}

# Half of the exchanges have the client of Python, the other half the server.
check_random() {
	serve_pharo
	within 1800 python python_h2.py client "$plain" "$tls" $((exchanges / 2)) "$seed"
	serves_still
	serve python uv run --quiet --script "$here/python_h2.py" server "$certificate" "$work/certificate/server.key"
	client 900 "(H2RandomExchanges to: 'http://localhost:$plain') seed: $seed; run: $((exchanges / 4))"
	client 900 "(H2RandomExchanges to: 'https://localhost:$tls' authorities: '$certificate') seed: $((seed + 1)); run: $((exchanges / 4))"
}

check_hostile() {
	serve_pharo
	within 600 python hostile.py attacks "$plain" "$whole" "$server_pid"
	within 1800 python hostile.py clients "$plain" "$tls" "$connections" "$server_pid" "$seed"
	serves_still
	serve hostile uv run --quiet --script "$here/hostile.py" server "$seed"
	client 900 "(H2HostileServers to: 'http://localhost:$plain') run: $((connections / 10))"
}

check_timing() {
	serve_pharo
	client 300 "(H2Timing http2: 'http://localhost:$plain' zinc: 'http://localhost:$zinc') run: 1000"
}

check_memory() {
	serve_pharo
	client 1800 "(H2ManyRequests to: 'http://localhost:$plain') run: $requests"
}

# The curl of the system, not one that was installed: only that one asks the system.
check_sites() {
	local curl=curl
	[ "$(uname -s)" != Darwin ] || curl=/usr/bin/curl
	within 900 python sites.py "$curl" "$vm" --headless "$(image_for client)" eval
}

mkdir "$work/image"
prepare_certificate
prepare_pharo
cd "$work" # Pharo writes PharoDebug.log where it is started.
for check in $checks; do
	echo
	echo "== $check"
	"check_$check"
	end_all
done
