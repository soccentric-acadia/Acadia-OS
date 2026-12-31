# Changelog

Notable changes to this repository, newest first.

## Unreleased

- Add the proprietary license notice, contributing guide, security policy and this changelog.
- kas: pin meta-acadia to the commit that ships modules.yaml and current Client/HAL SRCREVs (IVV-001)

## 2026-12-27

- Standardise README and add getting started guide and system diagram

## 2026-12-23

- Switch license from MIT to AGPL-3.0, with a production license option

## 2026-12-08

- Update META_ACADIA source revision in release lock file

## 2026-12-06

- build: pass --update to kas so layer repos are refreshed
- build: production and IV&V images

## 2026-12-04

- build: bump meta-acadia (security.md fix)
- build: kas-container works on hosts without git
- build: no-sudo setup; fresh-clone build works; re-pin layer sources
- ci: tailor Basecamp pipeline to repo build flow [skip ci]
- build: make 'help' the default target

## 2026-12-03

- Remove .github folder [skip ci]
- Add Basecamp pipeline [skip ci]

## 2026-12-02

- fix(kas): use master branches for the Acadia layers
- build: make the Docker build the default make target

## 2026-12-01

- Initial public release of Acadia-OS
