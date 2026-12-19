#!/bin/zsh
# Downloads the CI-built gifski helper (see .github/workflows/gifski.yml), verifies its checksum,
# and installs it into App/Resources/Helpers (git-ignored) plus its license into App/Resources/Licenses.
set -euo pipefail
root=${0:A:h:h}
lock=$root/scripts/gifski.lock
version=$(sed -n 's/^version=//p' $lock)
sha=$(sed -n 's/^sha256=//p' $lock)
dest=$root/App/Resources/Helpers/gifski
license=$root/App/Resources/Licenses/gifski-LICENSE.txt

if [[ -x $dest ]] && [[ "$($dest --version 2>/dev/null)" == "gifski $version" ]]; then
  echo "gifski $version already installed"; exit 0
fi
if [[ -z $sha ]]; then
  echo "scripts/gifski.lock has no sha256 yet: run the 'Build gifski' workflow and record its checksum" >&2; exit 1
fi

tmp=$(mktemp -d); trap 'rm -rf $tmp' EXIT
asset="gifski-$version-arm64.tar.xz"
# Anonymous download works once the repository is public; fall back to an authenticated gh
# (CI sets GH_TOKEN) so private forks and pre-public builds still work.
if ! curl -fsSL --retry 3 -o "$tmp/$asset" "https://github.com/lokielse/Kapt/releases/download/gifski-$version/$asset"; then
  gh release download "gifski-$version" --repo lokielse/Kapt --pattern "$asset" --dir "$tmp" --clobber
fi
actual=$(shasum -a 256 "$tmp/$asset" | awk '{print $1}')
if [[ $actual != $sha ]]; then
  echo "checksum mismatch for $asset: expected $sha, got $actual" >&2; exit 1
fi
tar -C "$tmp" -xJf "$tmp/$asset"
mkdir -p ${dest:h} ${license:h}
install -m 755 "$tmp/gifski" "$dest"
cp "$tmp/LICENSE" "$license"
echo "installed $($dest --version)"
