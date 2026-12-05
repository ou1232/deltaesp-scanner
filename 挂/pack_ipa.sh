#!/bin/bash
set -e
APP=".theos/_/Applications/DeltaScanner.app"
rm -rf Payload DeltaScanner.ipa
mkdir -p Payload
cp -R "$APP" Payload/
zip -qr DeltaScanner.ipa Payload
rm -rf Payload
echo "done: DeltaScanner.ipa"
