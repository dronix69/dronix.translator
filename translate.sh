#!/bin/bash

# Translate stdin into $1 (an ISO 639-1/639-3 code, default es) and print one
# JSON object on stdout:
#   {"ok":true,"translation":"...","source":"en","target":"es","backend":"google"}
#   {"ok":false,"error":"empty|network|deps|temp"}
#
# The text travels on stdin and inside a urlencoded request body, never on a
# command line, so it cannot be read from the process list or be mistaken for
# an argument. Both endpoints are fixed HTTPS hosts, every request is bounded
# in time and response size, and the reply is parsed with jq rather than
# interpolated anywhere.

set -o pipefail
umask 077

target=${1:-es}
[[ $target =~ ^[A-Za-z]{2,3}(-[A-Za-z0-9]{2,8})?$ ]] || target=es

max_chars=5000
max_bytes=$((max_chars * 4))

if ! command -v curl >/dev/null 2>&1 || ! command -v jq >/dev/null 2>&1; then
  printf '{"ok":false,"error":"deps"}\n'
  exit 0
fi

tmp=$(mktemp --tmpdir="${XDG_RUNTIME_DIR:-/tmp}" omarchy-translator.XXXXXX 2>/dev/null) || {
  printf '{"ok":false,"error":"temp"}\n'
  exit 0
}
trap 'rm -f -- "$tmp"' EXIT

# Bound the read before anything else looks at it.
head -c "$max_bytes" >"$tmp" 2>/dev/null || true

# Decode as UTF-8 (dropping invalid bytes), normalize newlines, trim, and cut
# to a character budget rather than a byte budget so a multi-byte letter is
# never split in half.
text=$(MAX_CHARS=$max_chars perl -MEncode=decode,FB_DEFAULT,encode -0777 -e '
  my $max = $ENV{MAX_CHARS} || 5000;
  local $/;
  my $raw = <STDIN>;
  $raw = "" unless defined $raw;
  # FB_DEFAULT replaces an invalid byte with U+FFFD instead of rejecting the
  # whole selection, so one bad byte cannot cost the rest of the text.
  my $decoded = eval { decode("UTF-8", $raw, FB_DEFAULT) };
  $decoded = "" unless defined $decoded;
  $decoded =~ s/\r\n?/\n/g;
  $decoded =~ s/^\s+|\s+$//g;
  print encode("UTF-8", substr($decoded, 0, $max));
' <"$tmp" 2>/dev/null) || text=""

if [[ -z $text ]]; then
  printf '{"ok":false,"error":"empty"}\n'
  exit 0
fi

translation=""
source=""
backend=""

# Primary backend: Google's public web endpoint. sl=auto asks it to detect the
# source language, which is what lets a selection from any app be translated
# without naming it first.
google_json=$(printf '%s' "$text" | curl -sS --fail --max-time 10 --max-filesize 500000 \
  -X POST "https://translate.googleapis.com/translate_a/single?client=gtx&sl=auto&tl=${target}&dt=t" \
  --data-urlencode "q@-" 2>/dev/null) || google_json=""

if [[ -n $google_json ]]; then
  translation=$(jq -r 'try ([.[0][]? | .[0]? | strings] | join("")) catch ""' <<<"$google_json" 2>/dev/null) || translation=""
  source=$(jq -r 'try (.[2] // "" | strings) catch ""' <<<"$google_json" 2>/dev/null) || source=""
  [[ -n $translation ]] && backend="google"
fi

# Fallback: MyMemory, a separate provider with its own quota. It accepts
# "autodetect" as the source, so it works when Google's reply named none.
# POST keeps the selected text in the body instead of the request URL.
if [[ -z $translation ]]; then
  mm_source=${source:-autodetect}
  mm_json=$(printf '%s' "$text" | curl -sS --fail --max-time 10 --max-filesize 500000 -X POST \
    "https://api.mymemory.translated.net/get" \
    --data-urlencode "q@-" \
    --data-urlencode "langpair=${mm_source}|${target}" 2>/dev/null) || mm_json=""

  if [[ -n $mm_json ]]; then
    mm_status=$(jq -r 'try (.responseStatus // 0 | tostring) catch "0"' <<<"$mm_json" 2>/dev/null) || mm_status="0"
    if [[ $mm_status == "200" ]]; then
      translation=$(jq -r 'try (.responseData.translatedText // "" | strings) catch ""' <<<"$mm_json" 2>/dev/null) || translation=""
      [[ -n $translation ]] && backend="mymemory"
      [[ -z $source ]] && source="auto"
    fi
  fi
fi

# One last guard: a backend can answer with a wall of text far beyond what a
# panel can show, and an unbounded reply must not reach the UI.
translation=$(printf '%s' "$translation" | head -c 40000)

if [[ -n $translation ]]; then
  # The translation arrives on stdin so it never appears in jq's argv, which
  # other local processes could read.
  printf '%s' "$translation" | jq -Rs --arg s "$source" --arg tg "$target" --arg b "$backend" \
    '{ok:true, translation:., source:$s, target:$tg, backend:$b}'
else
  printf '{"ok":false,"error":"network"}\n'
fi
