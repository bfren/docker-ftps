#!/bin/sh

#======================================================================================================================
# Smoke test: start the image normally (under S6, not with --entrypoint) and check:
#   1. the server starts, and accepts a login over TLS
#   2. a login without encryption is refused
#   3. TLS 1.2 and 1.3 are accepted, and TLS 1.0 and 1.1 are refused
#   4. with TLS 1.3 turned off, it is refused, and a file can be uploaded and downloaded without changing, over TLS
#      1.2 with modern ciphers
#
# Files are only transferred with TLS 1.3 turned off, because lftp's uploads are cut short with it - see 'Uploads fail or
# are cut short' in the README.
#
# The clients (lftp and openssl) run inside the container, so no ports need to be published.
#
# Usage: smoke.sh IMAGE_TAG
#======================================================================================================================

set -eu

IMAGE=${1:?Usage: smoke.sh IMAGE_TAG}
NAME=smoke-ftps-$$

# the only TLS 1.2 ciphers the clients offer, so the test fails if the server does not support modern ones
CIPHERS=ECDHE+AESGCM:ECDHE+CHACHA20
CLIENT_CONF=/tmp/smoke-openssl.cnf

cleanup() { docker rm -fv ${NAME} > /dev/null 2>&1 || true ; }
trap cleanup EXIT

# write a failure message, show the end of the container log and exit
fail() {
    echo "SMOKE TEST FAILED: $*"
    docker logs ${NAME} 2>&1 | tail -n 40
    exit 1
}

# run a command inside the container
in_container() { docker exec ${NAME} sh -c "$1" 2>&1; }

# log in as the FTP user, with encryption required, and run lftp commands - the FTP conversation is only shown on failure
ftps() {
    in_container "OPENSSL_CONF=${CLIENT_CONF} lftp -c 'debug 9; set cmd:fail-exit yes; set ftp:ssl-force yes; set ftp:ssl-protect-data yes; \
        open -u smoke,smoke-pass 127.0.0.1; $1'"
}

# connect using only one version of TLS, e.g. tls1_2, and a list of ciphers (TLS 1.3 has its own, which are all modern)
tls() {
    in_container "openssl s_client -connect 127.0.0.1:21 -starttls ftp -$1 -cipher '$2' < /dev/null" \
        || true
}

# check that the server accepts or refuses one version of TLS, e.g. accepts tls1_2 TLSv1.2 - when refusing, an alert means
# the server refused the connection, not the client
accepts() {
    OUTPUT=$(tls "$1" ${CIPHERS})
    echo "${OUTPUT}" | grep -q "New, $2, Cipher is" || fail "$2 was not accepted: ${OUTPUT}"
}
refuses() {
    # security level 0 lets the client offer TLS 1.0 and 1.1, which OpenSSL otherwise refuses to do itself
    OUTPUT=$(tls "$1" DEFAULT:@SECLEVEL=0)
    echo "${OUTPUT}" | grep -q "SSL alert number" || fail "expected the server to refuse $2: ${OUTPUT}"
}

# start the server with any extra docker run options, and wait up to 60 seconds for a login to work - a smaller key than
# the default makes the first start quicker, and the debug log is shown on failure
start() {
    cleanup
    docker run -d --name ${NAME} -e BF_FTPS_EXTERNAL_IP=127.0.0.1 -e BF_FTPS_VSFTPD_USER=smoke \
        -e BF_FTPS_VSFTPD_PASS=smoke-pass -e BF_FTPS_SSL_BITS=2048 -e BF_FTPS_VSFTPD_ENABLE_DEBUG_LOG=1 \
        "$@" ${IMAGE} > /dev/null
    in_container "printf 'openssl_conf = a\n[a]\nssl_conf = b\n[b]\nsystem_default = c\n[c]\nCipherString = ${CIPHERS}\n' \
        > ${CLIENT_CONF}" || fail "could not write the client configuration"
    T=60
    until OUTPUT=$(ftps "ls") ; do
        [ ${T} -gt 0 ] || fail "could not log in: ${OUTPUT}"
        [ "$(docker inspect -f '{{.State.Running}}' ${NAME})" = "true" ] || fail "the container stopped"
        sleep 1 ; T=$((T - 1))
    done
}

echo "Smoke testing ${IMAGE}."

# 1. login
start
echo " .. the server accepts a login over TLS"

# 2. login without encryption - check for the server's own refusal, as lftp could fail for another reason
OUTPUT=$(in_container "lftp -c 'debug 9; set ftp:ssl-allow no; open -u smoke,smoke-pass 127.0.0.1; ls'") \
    && fail "a login without encryption was accepted"
echo "${OUTPUT}" | grep -q "530 .*must use encryption" || fail "expected the server to refuse the login: ${OUTPUT}"
echo " .. a login without encryption is refused"

# 3. TLS versions
accepts tls1_2 TLSv1.2
accepts tls1_3 TLSv1.3
refuses tls1 TLSv1.0
refuses tls1_1 TLSv1.1
echo " .. TLS 1.2 and 1.3 are accepted, and TLS 1.0 and 1.1 are refused"

# 4. TLS 1.3 turned off
start -e BF_FTPS_VSFTPD_ENABLE_TLS13=0
accepts tls1_2 TLSv1.2
refuses tls1_3 TLSv1.3
echo " .. TLS 1.3 is refused when it is turned off"

in_container "head -c 1000000 /dev/urandom > /tmp/smoke-up" || fail "could not create a file to upload"
OUTPUT=$(ftps "put /tmp/smoke-up -o smoke.bin") || fail "could not upload a file: ${OUTPUT}"
OUTPUT=$(ftps "get smoke.bin -o /tmp/smoke-down") || fail "could not download a file: ${OUTPUT}"
in_container "cmp /tmp/smoke-up /files/smoke.bin && cmp /tmp/smoke-up /tmp/smoke-down" || fail "the file was changed"
ACCESS=$(in_container "stat -c '%U %a' /files/smoke.bin")
[ "${ACCESS}" = "smoke 600" ] || fail "the uploaded file has owner and mode '${ACCESS}', expected 'smoke 600'"
echo " .. a file was uploaded and downloaded, and only the FTP user can read it"

echo "Smoke test passed."
