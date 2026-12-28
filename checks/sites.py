# /// script
# requires-python = ">=3.10"
# ///
"""Compares which servers the client trusts with what the curl of the system does.

    sites.py CURL COMMAND...

COMMAND runs an expression of Pharo that is added to it. The servers are in sites.txt,
one in each line. After a name can stand why the two do not agree about it:

    cbc.badssl.com macOS Windows: the cipher is too weak for HTTP/2

A server that drops the connection is asked again a few times, and so is one about which
the two do not agree for no known reason. The check fails when they do not agree without a
reason. It also names a reason that is not needed any more, which is no failure: servers change.
"""

import concurrent.futures
import pathlib
import platform
import subprocess
import sys
import tempfile
import time

SYSTEM = {"Darwin": "macOS"}.get(platform.system(), platform.system())
# How many servers are asked at once, in each round. badssl.com is one computer, which
# drops connections when there are many.
ROUNDS = [8, 4, 2]
TRIES = 5
# What curl says of a wrong certificate when it does not end with 60. On Windows it can end
# with 35 then, as it does when the connection breaks.
REFUSALS = ["CRYPT_E_REVOKED", "SEC_E_CERT_EXPIRED", "SEC_E_UNTRUSTED_ROOT", "SEC_E_WRONG_PRINCIPAL", "SEC_E_CERT_UNKNOWN"]


def read_sites():
    """Each server, with the reason for a difference on this system or None."""
    sites = {}
    for line in pathlib.Path(__file__).with_name("sites.txt").read_text().splitlines():
        line = line.strip()
        if not line or line.startswith("#"):
            continue
        name, _, rest = line.partition(" ")
        systems, _, reason = rest.partition(": ")
        sites[name] = reason if SYSTEM in systems.split() else None
    return sites


def is_settled(reason, *answers):
    """Whether asking again can change nothing. An alert is an answer too: there is no common cipher."""
    verdicts = [verdict for verdict, _ in answers]
    if "unknown" not in verdicts:
        return verdicts[0] == verdicts[1] or reason is not None
    return all(verdict != "unknown" or "handshake failure" in said for verdict, said in answers) and (
        reason is not None or verdicts[0] == verdicts[1]
    )


def ask_curl(curl, site):
    for _ in range(TRIES):
        verdict, said = ask_curl_once(curl, site)
        if verdict != "unknown" or "handshake failure" in said:
            break
        time.sleep(1)
    return verdict, said


def ask_curl_once(curl, site):
    """curl has a verdict when TLS is finished, or when it says that the certificate is wrong."""
    done = subprocess.run(
        [curl, "-sS", "-o", "-", "-m", "10", "--range", "0-0", "-w", "\n%{exitcode} %{time_appconnect}", f"https://{site}/"],
        capture_output=True,
    )
    code, connected = done.stdout.decode("latin-1").rsplit("\n", 1)[-1].split()
    said = " ".join(done.stderr.decode(errors="replace").split())[:160]
    if code == "60" or any(each in said for each in REFUSALS):
        return "refused", said
    return ("accepted" if float(connected.replace(",", ".")) > 0 else "unknown"), said


def ask_pharo(command, sites, at_once):
    with tempfile.TemporaryDirectory() as directory:
        names, report = pathlib.Path(directory, "names").as_posix(), pathlib.Path(directory, "report").as_posix()
        pathlib.Path(names).write_text("\n".join(sites))
        done = subprocess.run(
            [*command, f"H2SiteCheck from: '{names}' to: '{report}' atOnce: {at_once}"], capture_output=True, text=True, errors="replace", timeout=300
        )
        if not pathlib.Path(report).exists():
            sys.exit(f"Pharo has written no report:\n{done.stdout}\n{done.stderr}")
        verdicts = {}
        for line in pathlib.Path(report).read_text(encoding="utf-8").splitlines():
            site, verdict, said = line.split("\t", 2)
            verdicts[site] = (verdict, said)
        return verdicts


def main():
    curl, *command = sys.argv[1:]
    print(subprocess.run([curl, "--version"], capture_output=True, text=True).stdout.splitlines()[0])
    sites = read_sites()
    names = list(sites)
    # So that the names that begin alike do not come one after the other.
    by_curl, by_pharo, rest = {}, {}, names[::3] + names[1::3] + names[2::3]
    for turn, at_once in enumerate(ROUNDS):
        if turn:
            time.sleep(3)
        # One after the other, for a server can refuse many connections at once.
        with concurrent.futures.ThreadPoolExecutor(at_once) as pool:
            new_curl = dict(zip(rest, pool.map(lambda site: ask_curl(curl, site), rest)))
        new_pharo = ask_pharo(command, rest, at_once)
        for site in rest:
            for old, new in (by_curl, new_curl), (by_pharo, new_pharo):
                if new[site][0] != "unknown" or site not in old:
                    old[site] = new[site]
        rest = [site for site in rest if not is_settled(sites[site], by_curl[site], by_pharo[site])]

    counts, failures = {}, 0
    for site, reason in sites.items():
        (curl_verdict, curl_said), (verdict, said) = by_curl[site], by_pharo[site]
        if verdict == curl_verdict:
            counts[verdict] = counts.get(verdict, 0) + 1
            if reason and verdict != "unknown":
                print(f"{site}: both say {verdict} now, so the reason is not needed: {reason}")
            continue
        failures += reason is None
        print(f"{site}: {verdict} by the client, {curl_verdict} by curl. {'Because ' + reason if reason else 'WITHOUT A REASON'}")
        for name, text in ("client", said), ("curl", curl_said):
            if text and not reason:
                print(f"    {name}: {text}")
    print(f"{len(sites)} servers. The same verdict: " + ", ".join(f"{count} {verdict}" for verdict, count in sorted(counts.items())))
    sys.exit(f"{failures} differences have no reason" if failures else 0)


main()
