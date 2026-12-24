#!/bin/sh

#======================================================================================================================
# Smoke test: start the image normally (under S6, not with --entrypoint) and check:
#   1. the server starts, and accepts a login over TLS
#   2. a file can be uploaded and downloaded without changing, and only the FTP user can read it on the server
#   3. a login without encryption is refused
#   4. TLS 1.2 is accepted, and TLS 1.0 is refused
#
# The clients (lftp and openssl) run inside the container, so no ports need to be published.
#
# Usage: smoke.sh IMAGE_TAG
#======================================================================================================================

set -eu

IMAGE=${1:?Usage: smoke.sh IMAGE_TAG}
NAME=smoke-ftps-$$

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
    in_container "lftp -c 'debug 9; set cmd:fail-exit yes; set ftp:ssl-force yes; set ftp:ssl-protect-data yes; \
        open -u smoke,smoke-pass 127.0.0.1; $1'"
}

# connect using only one version of TLS, e.g. tls1_2 - security level 0 lets the client offer TLS 1.0, which OpenSSL
# otherwise refuses to do itself, so the test would pass whatever the server allowed
tls() {
    in_container "openssl s_client -connect 127.0.0.1:21 -starttls ftp -$1 -cipher 'DEFAULT:@SECLEVEL=0' < /dev/null" \
        || true
}

echo "Smoke testing ${IMAGE}."

# 1. login - a smaller key than the default makes the first start quicker, and the debug log is shown on failure
docker run -d --name ${NAME} -e BF_FTPS_EXTERNAL_IP=127.0.0.1 -e BF_FTPS_VSFTPD_USER=smoke \
    -e BF_FTPS_VSFTPD_PASS=smoke-pass -e BF_FTPS_SSL_BITS=2048 -e BF_FTPS_VSFTPD_ENABLE_DEBUG_LOG=1 \
    ${IMAGE} > /dev/null
T=60
until OUTPUT=$(ftps "ls") ; do
    [ ${T} -gt 0 ] || fail "could not log in: ${OUTPUT}"
    [ "$(docker inspect -f '{{.State.Running}}' ${NAME})" = "true" ] || fail "the container stopped"
    sleep 1 ; T=$((T - 1))
done
echo " .. the server accepts a login over TLS"

# TEMPORARY: compare uploads over TLS 1.3 and 1.2, to find why they are cut short - to be removed
in_container "sed -i 's/^#debug_ssl=YES/debug_ssl=YES/' /etc/vsftpd/vsftpd.conf && kill -HUP \$(pidof vsftpd)" || true
in_container "printf 'openssl_conf = a\n[a]\nssl_conf = b\n[b]\nsystem_default = c\n[c]\nMaxProtocol = TLSv1.2\n' > /tmp/tls12.cnf"
for SIZE in 10000 300000 1000000 10000000 ; do
    in_container "head -c ${SIZE} /dev/urandom > /tmp/exp"
    for CONF in /etc/ssl/openssl.cnf /tmp/tls12.cnf ; do
        for N in 1 2 3 ; do
            in_container "rm -f /files/exp; OPENSSL_CONF=${CONF} lftp -c 'set net:max-retries 1; \
                open -u smoke,smoke-pass 127.0.0.1; put /tmp/exp -o exp' > /tmp/exp.log 2>&1; \
                echo \"EXP size=${SIZE} conf=${CONF} run=${N} exit=\$? stored=\$(stat -c %s /files/exp)\"; \
                grep -o 'SSL version: [^,]*' /var/log/vsftpd.log | tail -n 1" || true
        done
    done
done

# 2. upload and download
in_container "head -c 1000000 /dev/urandom > /tmp/smoke-up" || fail "could not create a file to upload"
OUTPUT=$(ftps "put /tmp/smoke-up -o smoke.bin") || fail "could not upload a file: ${OUTPUT}"
OUTPUT=$(ftps "get smoke.bin -o /tmp/smoke-down") || fail "could not download a file: ${OUTPUT}"
in_container "cmp /tmp/smoke-up /files/smoke.bin && cmp /tmp/smoke-up /tmp/smoke-down" || fail "the file was changed"
ACCESS=$(in_container "stat -c '%U %a' /files/smoke.bin")
[ "${ACCESS}" = "smoke 600" ] || fail "the uploaded file has owner and mode '${ACCESS}', expected 'smoke 600'"
echo " .. a file was uploaded and downloaded"

# 3. login without encryption - check for the server's own refusal, as lftp could fail for another reason
OUTPUT=$(in_container "lftp -c 'debug 9; set ftp:ssl-allow no; open -u smoke,smoke-pass 127.0.0.1; ls'") \
    && fail "a login without encryption was accepted"
echo "${OUTPUT}" | grep -q "530 .*must use encryption" || fail "expected the server to refuse the login: ${OUTPUT}"
echo " .. a login without encryption is refused"

# 4. TLS versions - an alert means the server refused the connection, not the client
OUTPUT=$(tls tls1_2)
echo "${OUTPUT}" | grep -q "New, TLSv1.2, Cipher is" || fail "TLS 1.2 was not accepted: ${OUTPUT}"
OUTPUT=$(tls tls1)
echo "${OUTPUT}" | grep -q "SSL alert number" || fail "expected the server to refuse TLS 1.0: ${OUTPUT}"
echo " .. TLS 1.2 is accepted and TLS 1.0 is refused"

echo "Smoke test passed."
