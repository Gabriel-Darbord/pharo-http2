#!/usr/bin/env bash
# Checks this checkout against other programs. docs/checks.md says what for.
#
#   checks/run.sh                    all checks, on Pharo 14
#   PHARO=130 checks/run.sh h2spec   one of them, on Pharo 13
#
# The checks: hpack h2spec peers nginx random hostile timing memory
#
# Three more run only when they are named: tests, which are those of the image, sites,
# which needs the Internet, and trust, which changes whom this computer trusts. It runs
# only in CI, on macOS and Windows.
#
# It downloads the newest image and VM of that Pharo. To use others:
#
#   HTTP2_IMAGE=some.image HTTP2_VM=/path/to/pharo checks/run.sh
#
# The image is copied and not changed. EXCHANGES, CONNECTIONS and REQUESTS are how
# many the checks random, hostile and memory make, SEED begins their random numbers.
#
# Needs curl with HTTP/2 (or its path in $CURL), git, openssl, unzip and uv
# (https://docs.astral.sh/uv/), and docker for nginx. Downloads are kept in ~/.cache/pharo-http2 (or $HTTP2_CACHE).
# Everything else is in a temporary directory, which is removed at the end with all
# processes. Every server listens on this machine only.
#
# On Windows it runs in Git Bash.
set -euo pipefail

HPACK_CASES=8a1406e7d14bfcb6c046021f13cc15cfb162726d
H2SPEC=2.6.0
NGINX=nginx:1.31.11-alpine@sha256:25a0ee122bb000ec1286aa01f6dd34c8e01fb1a2c730e723398c513093cdc2c8

checks=${*:-hpack h2spec peers nginx random hostile timing memory}
pharo=${PHARO:-140}
exchanges=${EXCHANGES:-10000}
connections=${CONNECTIONS:-50000}
requests=${REQUESTS:-100000}
seed=${SEED:-1}
curl=${CURL:-curl}

case $(uname -s) in
	Darwin) system=darwin ;;
	MINGW* | MSYS*) system=windows ;;
	*) system=linux ;;
esac

# The path of a directory as every program understands it: C:/Users on Windows, where
# only the shell knows /c/Users.
path_of() {
	if [ $system = windows ]; then cygpath -am "$1"; else (cd "$1" && pwd); fi
}
# So the shell has no path to translate, and must not take /CN=localhost for one.
[ $system != windows ] || export MSYS2_ARG_CONV_EXCL='*'

here=$(path_of "$(dirname "$0")")
checkout=$(path_of "$here/..")
cache=${HTTP2_CACHE:-$HOME/.cache/pharo-http2}
mkdir -p "$cache"
cache=$(path_of "$cache")
work=$(path_of "$(mktemp -d "${TMPDIR:-/tmp}/pharo-http2.XXXXXX")")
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
	for log in pharo python hostile system; do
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

# Windows has a tar that reads zip files, and Git Bash has no unzip.
unpack() {
	if [ $system = windows ]; then
		mkdir -p "$2"
		"$(cygpath -m -S)/tar.exe" -xf "$1" -C "$2"
	else
		unzip -q "$1" -d "$2"
	fi
}

prepare_pharo() {
	local vm_system
	if [ -n "${HTTP2_IMAGE:-}" ]; then
		vm=${HTTP2_VM:?HTTP2_VM is the VM for HTTP2_IMAGE}
		vm=$(path_of "$(dirname "$vm")")/$(basename "$vm")
		cp "$HTTP2_IMAGE" "$work/image/pharo.image"
		cp "${HTTP2_IMAGE%.image}.changes" "$work/image/pharo.changes"
		cp "$(dirname "$HTTP2_IMAGE")"/*.sources "$work/image/"
	else
		vm_system=$(uname -s)
		[ $system != windows ] || vm_system=Windows
		curl -fsSL --retry 3 -o "$work/image.zip" "https://files.pharo.org/image/$pharo/latest-64.zip"
		curl -fsSL --retry 3 -o "$work/vm.zip" \
			"https://files.pharo.org/get-files/$pharo/pharo-vm-$vm_system-$(uname -m)-stable.zip"
		unpack "$work/image.zip" "$work/image"
		unpack "$work/vm.zip" "$work/vm"
		mv "$work"/image/*.image "$work/image/pharo.image"
		mv "$work"/image/*.changes "$work/image/pharo.changes"
		case $system in
			darwin) vm=$work/vm/Pharo.app/Contents/MacOS/Pharo ;;
			windows) vm=$work/vm/PharoConsole.exe ;;
			*) vm=$work/vm/pharo ;;
		esac
	fi
	# An eval that ends with --save would keep what the image does at that moment.
	within 600 "$vm" --headless "$work/image/pharo.image" eval --save "Metacello new
		baseline: 'HTTP2';
		repository: 'tonel://$checkout/src';
		onConflictUseIncoming;
		load: 'all'.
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

# With the certificate of this directory.
serve_pharo() {
	local directory=${1:-$work/certificate}
	serve pharo "$vm" --headless "$(image_for server)" eval \
		"H2CheckServer runWithCertificate: '$directory/server.pem' key: '$directory/server.key'"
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

check_tests() {
	within 900 "$vm" --headless "$(image_for client)" test --no-xterm --fail-on-failure HTTP2-HPACK-Tests HTTP2-Tests
}

# An authority that the system learns to trust, then distrusts, then forgets.
check_trust() {
	local authority=$work/trust/authority.pem
	[ -n "${CI:-}" ] || { echo "trust changes whom this computer trusts, so it runs only in CI" >&2; return 1; }
	prepare_authority "$work/trust"
	serve_pharo "$work/trust"
	client_says refused "an unknown authority"
	system_trusts "$authority"
	client_says accepted "an authority that was added to the system"
	system_distrusts "$authority"
	client_says refused "an authority that the system distrusts"
	system_forgets "$authority"
	client_says refused "an authority that was removed from the system"
	serves_still
}

# The authority, and a certificate of it for a server. Its name is of this run only.
prepare_authority() {
	mkdir "$1"
	authority_name="HTTP2 check $(basename "$work")"
	openssl req -x509 -newkey rsa:2048 -nodes -days 2 -subj "/CN=$authority_name" \
		-addext 'keyUsage=critical,keyCertSign,cRLSign' \
		-keyout "$1/authority.key" -out "$1/authority.pem" 2>"$work/openssl.log"
	openssl req -newkey rsa:2048 -nodes -subj /CN=localhost -keyout "$1/server.key" -out "$1/server.csr" 2>>"$work/openssl.log"
	printf 'subjectAltName=DNS:localhost\nextendedKeyUsage=serverAuth\n' >"$1/extensions"
	openssl x509 -req -in "$1/server.csr" -CA "$1/authority.pem" -CAkey "$1/authority.key" -CAcreateserial \
		-days 2 -extfile "$1/extensions" -out "$1/server.pem" 2>>"$work/openssl.log"
}

# The system may need a moment before all its parts know about a change.
client_says() {
	local expected=$1 answer=
	for _ in 1 2 3 4 5; do
		answer=$(client 60 "[ (H2Client to: 'https://localhost:$tls') get: '/'. 'accepted' ]
			on: H2TLSError do: [ :error | 'refused: ' , error messageText ]")
		[ "${answer%%:*}" != "$expected" ] || { echo "$2: $answer"; return 0; }
		sleep 2
	done
	echo "$2 should be $expected, but: $answer" >&2
	return 1
}

system_trusts() {
	case $system in
		darwin)
			sudo security authorizationdb write com.apple.trust-settings.admin allow
			sudo security add-trusted-cert -d -r trustRoot -k /Library/Keychains/System.keychain "$1" ;;
		windows) certutil.exe -f -addstore Root "$1" ;;
		*) echo "On Linux OpenSSL reads the authorities, and no system judges" >&2; return 1 ;;
	esac >>"$work/system.log"
}

system_distrusts() {
	case $system in
		darwin) sudo security add-trusted-cert -d -r deny -k /Library/Keychains/System.keychain "$1" ;;
		windows) certutil.exe -f -addstore Disallowed "$1" ;;
	esac >>"$work/system.log"
}

system_forgets() {
	case $system in
		darwin)
			sudo security remove-trusted-cert -d "$1"
			sudo security delete-certificate -c "$authority_name" /Library/Keychains/System.keychain ;;
		windows)
			certutil.exe -delstore Disallowed "$authority_name"
			certutil.exe -delstore Root "$authority_name" ;;
	esac >>"$work/system.log"
}

check_hpack() {
	local cases=$cache/hpack-test-case-$HPACK_CASES
	if [ ! -d "$cases" ]; then
		git init -q "$work/cases"
		git -C "$work/cases" fetch -q --depth 1 https://github.com/http2jp/hpack-test-case "$HPACK_CASES"
		git -C "$work/cases" checkout -q FETCH_HEAD
		cp -R "$work/cases" "$cases" # Windows can refuse to move what git has just written.
	fi
	client 600 "(HPACKStories in: '$cases' asFileReference) checkDecoder"
	client 300 "((HPACKStories in: '$cases' asFileReference) writeEncodedTo: '$work/encoded' asFileReference) asString , ' blocks written'"
	within 300 python hpack_read.py "$work/encoded"
}

check_h2spec() {
	local sum h2spec=$cache/h2spec-$H2SPEC archive=h2spec_${system}_amd64.tar.gz
	case $system in
		darwin) sum=981cb9f90a6f5e36300063022bd4eb7438d3dcf66d63a146a8541359697d1601 ;;
		windows)
			h2spec=$h2spec.exe archive=h2spec_windows_amd64.zip
			sum=57b608578bd9c8c3b6b821c2ab64925a6caee16185b356fff611a7a86fe8e697 ;;
		*) sum=157ee0de702e01ad40e752dbf074b366027e550c8e7504f9450da2809e279318 ;;
	esac
	if [ ! -x "$h2spec" ]; then
		curl -fsSL --retry 3 -o "$work/$archive" \
			"https://github.com/summerwind/h2spec/releases/download/v$H2SPEC/$archive"
		[ "$(checksum "$work/$archive")" = "$sum" ] || { echo "This is not the h2spec expected" >&2; return 1; }
		mkdir "$work/h2spec"
		if [ $system = windows ]; then
			unpack "$work/$archive" "$work/h2spec"
			mv "$work/h2spec/h2spec.exe" "$h2spec"
		else
			tar -xzf "$work/$archive" -C "$work/h2spec"
			mv "$work/h2spec/h2spec" "$h2spec"
		fi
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
	check_curl "http://localhost:$plain" 1.1 --http1.1
	check_curl "http://localhost:$plain" 1.1 --http2 # It asks to change to HTTP/2, which RFC 9113 has dropped.
	check_curl "http://localhost:$plain" 2 --http2-prior-knowledge
	check_curl "https://localhost:$tls" 1.1 --http1.1
	check_curl "https://localhost:$tls" 2 --http2
	check_curl "https://localhost:$tls" 2 --http2-prior-knowledge
	within 120 python httpx_client.py "$plain" "$tls" "$certificate"
	serves_still
}

# With this option, curl has to speak this version and to get the answers that are right.
# What begins with @ or has braces is in a file, for the curl of MSYS2 would expand it.
check_curl() {
	local url=$1 expected=$2 option=$3 version
	head -c 5000000 /dev/urandom >"$work/sent"
	printf 'data-binary = "@%s"\nwrite-out = "%%{http_version}"\n' "$work/sent" >"$work/curl.config"
	version=$("$curl" -fsS --max-time 60 "$option" --cacert "$certificate" -K "$work/curl.config" \
		-o "$work/received" "$url/echo")
	cmp "$work/sent" "$work/received"
	[ "$version" = "$expected" ] || { echo "curl $option spoke HTTP/$version" >&2; return 1; }
	[ "$("$curl" -fsS --max-time 60 "$option" --cacert "$certificate" "$url/")" = Hello ]
	echo "$("$curl" --version | sed -n '1s/^\(curl [^ ]*\).*\(nghttp2[^ ]*\).*/\1 with \2/p') $option, ${url%%:*}: HTTP/$version, 5 MB in both directions"
}

check_nginx() {
	local plain_port tls_port old_port
	container=$(docker run -d --rm \
		-p 127.0.0.1::8080 -p 127.0.0.1::8443 -p 127.0.0.1::8444 \
		-v "$here/nginx.conf:/etc/nginx/nginx.conf:ro" -v "$work/certificate:/certificate:ro" "$NGINX")
	port_of() { docker port "$container" "$1" | sed -n '1s/.*://p'; }
	plain_port=$(port_of 8080) tls_port=$(port_of 8443) old_port=$(port_of 8444)
	for _ in $(seq 100); do
		"$curl" -fsS --http2-prior-knowledge -o /dev/null "http://localhost:$plain_port/hello" 2>/dev/null && break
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
	local process=$server_pid
	[ $system != windows ] || process=$(cat "/proc/$server_pid/winpid") # The number that Windows knows.
	within 600 python hostile.py attacks "$plain" "$whole" "$process"
	within 1800 python hostile.py clients "$plain" "$tls" "$connections" "$process" "$seed"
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
	local curl=$curl
	[ $system != darwin ] || curl=/usr/bin/curl
	[ $system != windows ] || curl=$(cygpath -m -S)/curl.exe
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
