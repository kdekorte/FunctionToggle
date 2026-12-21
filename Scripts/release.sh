#!/bin/bash
#
# Release management for FunctionToggle.
#
# Usage:
#   scripts/release.sh status   Show the current version and release status
#   scripts/release.sh tag      Create and push the v<version> tag
#   scripts/release.sh package  Build release ZIP and source ZIP artifacts
#   scripts/release.sh release  Create the GitHub release and upload artifacts
#   scripts/release.sh cask     Update the Homebrew cask version and SHA-256
#   scripts/release.sh all      Run tag, release, then cask
#
# Requires GitHub CLI (gh), authenticated with: gh auth login

set -euo pipefail

cd "$(dirname "$0")/.."

APP_NAME="FunctionToggle"
REPO="kdekorte/FunctionToggle"
VERSION=$(/usr/libexec/PlistBuddy -c 'Print :CFBundleShortVersionString' Info.plist)
TAG="v${VERSION}"
CASK="Casks/functiontoggle.rb"
ZIP="${APP_NAME}-${VERSION}.zip"
SOURCE_ZIP="${APP_NAME}-${VERSION}-source.zip"
ZIP_URL="https://github.com/${REPO}/releases/download/${TAG}/${ZIP}"

info()    { printf "\033[1;34m==>\033[0m \033[1m%s\033[0m\n" "$1"; }
success() { printf "\033[1;32m==>\033[0m \033[1m%s\033[0m\n" "$1"; }
error()   { printf "\033[1;31mError:\033[0m %s\n" "$1" >&2; exit 1; }

require_gh() {
    command -v gh >/dev/null 2>&1 || error "GitHub CLI (gh) is required. Install with: brew install gh"
    gh auth status >/dev/null 2>&1 || error "Not authenticated. Run: gh auth login"
}

show_status() {
    info "${APP_NAME} release status"
    echo "  Version:     ${VERSION}"
    echo "  Tag:         ${TAG}"
    echo "  Cask:        ${CASK}"
    echo "  Release ZIP: ${ZIP_URL}"
    echo

    if git rev-parse "${TAG}" >/dev/null 2>&1; then
        success "Tag ${TAG} exists locally"
    else
        echo "  Tag ${TAG} has not been created yet"
    fi

    if command -v gh >/dev/null 2>&1; then
        if gh release view "${TAG}" --repo "${REPO}" >/dev/null 2>&1; then
            success "GitHub release ${TAG} exists"
        else
            echo "  GitHub release ${TAG} has not been created yet"
        fi
    fi
}

do_tag() {
    info "Tagging release ${TAG}"
    if git rev-parse "${TAG}" >/dev/null 2>&1; then
        error "Tag ${TAG} already exists. Bump CFBundleShortVersionString in Info.plist first."
    fi
    if ! git diff --quiet || ! git diff --cached --quiet; then
        error "Working tree is dirty. Commit all changes before tagging."
    fi

    git tag -a "${TAG}" -m "Release ${VERSION}"
    git push origin "${TAG}"
    success "Tag ${TAG} created and pushed"
}

do_package() {
    info "Building and testing ${APP_NAME}"
    make clean
    make test-preferences app test-hid-mode

    rm -f "build/${ZIP}" "build/${SOURCE_ZIP}"
    ditto -c -k --sequesterRsrc --keepParent "build/${APP_NAME}.app" "build/${ZIP}"
    success "Created build/${ZIP}"

    if git rev-parse "${TAG}" >/dev/null 2>&1; then
        git archive --format=zip --output="build/${SOURCE_ZIP}" "${TAG}"
    else
        git archive --format=zip --output="build/${SOURCE_ZIP}" HEAD
    fi
    success "Created build/${SOURCE_ZIP}"
}

do_release() {
    require_gh
    git rev-parse "${TAG}" >/dev/null 2>&1 || error "Tag ${TAG} does not exist. Run '$0 tag' first."
    if gh release view "${TAG}" --repo "${REPO}" >/dev/null 2>&1; then
        error "GitHub release ${TAG} already exists. Bump CFBundleShortVersionString in Info.plist first."
    fi

    do_package
    [ -f "build/${ZIP}" ] || error "Release ZIP was not created."
    [ -f "build/${SOURCE_ZIP}" ] || error "Source ZIP was not created."

    info "Creating GitHub release ${TAG}"
    gh release create "${TAG}" \
        --repo "${REPO}" \
        --title "${APP_NAME} ${VERSION}" \
        --generate-notes \
        "build/${ZIP}" \
        "build/${SOURCE_ZIP}"
    success "Release created: ${ZIP_URL}"
}

do_cask() {
    git rev-parse "${TAG}" >/dev/null 2>&1 || error "Tag ${TAG} does not exist. Run '$0 tag' first."
    [ -f "${CASK}" ] || error "Cask not found: ${CASK}"

    info "Downloading ${ZIP_URL} to calculate SHA-256"
    SHA256=$(curl -fsSL "${ZIP_URL}" | shasum -a 256 | awk '{print $1}')
    if [ -z "${SHA256}" ] || [ "${#SHA256}" -ne 64 ] || [ "${SHA256}" = "e3b0c44298fc1c149afbf4c8996fb92427ae41e4649b934ca495991b7852b855" ]; then
        error "Could not download the release ZIP. Run '$0 release' first."
    fi

    sed -E -i '' "s|^  version .*|  version \"${VERSION}\"|" "${CASK}"
    sed -E -i '' "s|^  sha256 .*|  sha256 \"${SHA256}\"|" "${CASK}"
    success "Updated ${CASK}"
    echo "  Version: ${VERSION}"
    echo "  SHA256:  ${SHA256}"
    echo ""
    echo "Commit and push the updated cask:"
    echo "  git add ${CASK}"
    echo "  git commit -m \"Update cask for ${VERSION}\""
    echo "  git push"
}

case "${1:-status}" in
    status)  show_status ;;
    tag)     do_tag ;;
    package) do_package ;;
    release) do_release ;;
    cask)    do_cask ;;
    all)     do_tag; do_release; do_cask ;;
    *)
        echo "Usage: $0 {status|tag|package|release|cask|all}" >&2
        exit 1
        ;;
esac