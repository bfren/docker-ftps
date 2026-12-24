# Changelog

All notable changes to this project will be documented in this file.

The format is based on [Keep a Changelog](https://keepachangelog.com/en/1.1.0/),
and this project adheres to [Semantic Versioning](https://semver.org/spec/v2.0.0.html).

## [6.0.10] - Unreleased

### Added

- `BF_FTPS_VSFTPD_ENABLE_TLS13` - set it to `0` to turn off TLS 1.3, for clients whose uploads are cut short with
  `426 Failure reading network stream` (e.g. `lftp`). TLS 1.3 stays on by default. The README explains the problem, and
  what to do in some clients.

## [6.0.9] - 2026-12-23

### Changed

- Base image updated to `bfren/alpine-s6` [7.1.3](https://github.com/bfren/docker-alpine-s6/blob/v7.1.3/CHANGELOG.md),
  which includes `tzdata`, so setting `BF_TZ` no longer needs network access when the container starts.
  vsftpd stays on 3.0.5.

## [6.0.8] - 2026-12-21

### Changed

- Base image updated to `bfren/alpine-s6` [7.1.2](https://github.com/bfren/docker-alpine-s6/blob/v7.1.2/CHANGELOG.md),
  which moves to Nushell 0.118.0 - your own Nushell scripts may need changes. vsftpd stays on 3.0.5.

## [6.0.7] - 2026-12-16

### Security

- Base image updated to `bfren/alpine-s6` [7.1.1](https://github.com/bfren/docker-alpine-s6/blob/v7.1.1/CHANGELOG.md),
  which moves to Alpine 3.25.1 and fixes a use-after-free in BusyBox `awk` (CVE-2026-38753). vsftpd stays on 3.0.5.

## [6.0.6] - 2026-12-06

### Changed

- Base image updated to `bfren/alpine-s6` [7.1.0](https://github.com/bfren/docker-alpine-s6/blob/v7.1.0/CHANGELOG.md),
  which moves from Alpine 3.24 to 3.25, `bfren/alpine` 4.1.0 and BusyBox 1.38.0. vsftpd stays on
  3.0.5.

## [6.0.5] - 2026-12-03

### Changed

- Base image updated to `bfren/alpine-s6` [7.0.4](https://github.com/bfren/docker-alpine-s6/blob/v7.0.4/CHANGELOG.md),
  which adds `bf pkg install --fallback-revision` and `bf pkg installed`.

## [6.0.4] - 2026-11-25

### Added

- `docker-compose.yml` - the Quickstart example as a file you can copy.

### Changed

- Base image updated to `bfren/alpine-s6` 7.0.3, which rebuilds BusyBox, figlet and Nushell without changing
  their versions - see the [Alpine + S6 changelog](https://github.com/bfren/docker-alpine-s6/blob/main/CHANGELOG.md).

### Fixed

- README: the Quickstart is now numbered steps, with the `.env` file it uses and the firewall ports it needs.
- README: fixing a directory Docker created in place of the certificate file is now a list of steps.

## [6.0.3] - 2026-11-11

### Fixed

- Logins failed with `500 OOPS: setgid` in some user namespaces (e.g. Podman with `UserNS=auto`), because 6.0.2
  ran vsftpd's unprivileged process as `nobody` (uid and gid 65534), which they don't map. It now runs as a
  dedicated `vsftpd` user with low ids, which still can't reach your files. That name is now reserved: the
  container won't start if `BF_FTPS_VSFTPD_USER` is `vsftpd`.

## [6.0.2] - 2026-11-10

### Changed

- Base image updated to `bfren/alpine-s6` 7.0.2, which updates Nushell to 0.117.0 (your own Nushell scripts may
  need changes), keeps the container starting when `BF_TZ` cannot be set, and no longer hides `CURRENT_FILE` and
  `FILE_PWD` from services - see the
  [Alpine + S6 changelog](https://github.com/bfren/docker-alpine-s6/blob/main/CHANGELOG.md).

### Security

- vsftpd no longer runs its unprivileged process (`nopriv_user`) as the FTP user, who owns `/files` - it uses
  vsftpd's default unprivileged user, so the process that handles network input can't reach your files.
- The configuration no longer turns on TLS 1.0 (`ssl_tlsv1`) - TLS versions are left at vsftpd's defaults. SSL 2
  and 3 are still refused.

## [6.0.1] - 2026-11-06

### Changed

- Base image updated to `bfren/alpine-s6` 7.0.1, which moves to Alpine 3.24.4 (with security fixes) and rebuilds
  BusyBox, figlet and Nushell - see the
  [Alpine + S6 changelog](https://github.com/bfren/docker-alpine-s6/blob/main/CHANGELOG.md).

## [6.0.0] - 2026-11-05

### Changed

- **Breaking:** base image updated to `bfren/alpine-s6` 7.0.0 - see the
  [Alpine + S6 changelog](https://github.com/bfren/docker-alpine-s6/blob/main/CHANGELOG.md).
  `bf env set` must now run as root.
- Images are built and published by the shared `bfren/docker` build workflow (`build.yml`), replacing the separate
  `dev.yml` and `publish.yml` workflows.

[6.0.10]: https://github.com/bfren/docker-ftps/compare/v6.0.9...v6.0.10
[6.0.9]: https://github.com/bfren/docker-ftps/compare/v6.0.8...v6.0.9
[6.0.8]: https://github.com/bfren/docker-ftps/compare/v6.0.7...v6.0.8
[6.0.7]: https://github.com/bfren/docker-ftps/compare/v6.0.6...v6.0.7
[6.0.6]: https://github.com/bfren/docker-ftps/compare/v6.0.5...v6.0.6
[6.0.5]: https://github.com/bfren/docker-ftps/compare/v6.0.4...v6.0.5
[6.0.4]: https://github.com/bfren/docker-ftps/compare/v6.0.3...v6.0.4
[6.0.3]: https://github.com/bfren/docker-ftps/compare/v6.0.2...v6.0.3
[6.0.2]: https://github.com/bfren/docker-ftps/compare/v6.0.1...v6.0.2
[6.0.1]: https://github.com/bfren/docker-ftps/compare/v6.0.0...v6.0.1
[6.0.0]: https://github.com/bfren/docker-ftps/compare/v5.2.5...v6.0.0
