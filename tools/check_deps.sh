#!/bin/bash
# Compares what the build uses with the newest stable versions. Only warns: an
# update is made on purpose and tested, see CLAUDE.md.
#   tools/check_deps.sh
set -u
cd "$(dirname "$0")/.."
BUILD=.github/workflows/build.yml
OLD=0

# name, version in use, newest version
compare() {
  if [ -z "$3" ]; then
    echo "$1: neueste Version nicht abrufbar"
  elif [ "$2" = "$3" ]; then
    echo "$1 $2: aktuell"
  else
    echo "::warning::$1 $2 ist veraltet, neu: $3"
    OLD=1
  fi
}

tags() {
  timeout 30 git ls-remote --tags --refs "https://github.com/$1" | sed 's#.*refs/tags/##' | grep -E "$2" | sort -V | tail -1
}

compare "Godot" "$(sed -n 's/^ *GODOT_VERSION: "\(.*\)"/\1/p' $BUILD)" "$(tags godotengine/godot '^[0-9.]+-stable$' | sed 's/-stable//')"
for a in $(grep -oE 'uses: [^ ]+@v[0-9]+' $BUILD | sed 's/uses: //' | sort -u); do
  compare "${a%@*}" "${a#*@}" "$(tags "${a%@*}" '^v[0-9.]+$' | cut -d. -f1)"
done
[ $OLD = 0 ] && echo "Alles aktuell."
exit 0
