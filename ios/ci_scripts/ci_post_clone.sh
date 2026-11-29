#!/bin/sh
# Xcode Cloud: the Xcode project isn't checked in (XcodeGen makes it from
# project.yml), so install XcodeGen and generate it right after the clone.
set -e
brew install xcodegen
cd "$CI_PRIMARY_REPOSITORY_PATH/ios"
xcodegen generate
