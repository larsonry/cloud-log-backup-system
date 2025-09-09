#!/usr/bin/env bash
set -euo pipefail			# Stops silent bad runs


#defaults (override with flags or MODE env)
SRC_DIR="./data/logs"
ARCHIVE_DIR="./archive"
DAYS=7
MODE="${MODE:-dry}"			# dry | run
FORCE=0					# 1 = ignore age filter
VERBOSE=0

#Usage/Help
usage() {
  cat <<'EOF'
Usage: archive_logs.sh [-s SRC_DIR] [-a ARCHIVE_DIR] [-d DAYS] [--force] [--run] [--verbose]
Env override: MODE=dry|run

Options:
  -s Sorce dir for .log files		(default: ./data/logs)
  -a Archive output dir			(default: ./archive)
  -d Age in days (uses -mtime +N)	(default: 7)
  --force	Archive regardless of age (ignores -mtime)
  --run		Execute actions (equivalent to MODE=run)
  --verbose	Extra output
  --help	Show this help
Examples:
  MODE=dry	./scripts/archive_logs.sh -s ./data/logs -a ./archive -d 7
  MODE=run	./scripts/archive_logs.sh --force
EOF
}

#Parse args (long flags)
while [[ $# -gt 0 ]]; do
  case "$1" in
    --force)	FORCE=1; shift ;;
    --run)	MODE="run"; shift ;;
    --verbose)	VERBOSE=1; shift ;;
    --help)	usage; exit 0 ;;
    --)		shift; break ;;		# end of flags
    -*)		break ;;		# start of short flags, handled below
    *)		# ignore stray non-flag args (none expected)
		shift ;;
  esac
done

# short flags
while getopts ":s:a:d:" opt; do
  case "$opt" in
    s) SRC_DIR="$OPTARG" ;;
    a) ARCHIVE_DIR="$OPTARG" ;;
    d) DAYS="$OPTARG" ;;
    \?) echo "Unknown option: -$OPTARG" >&2; usage; exit 2 ;;
    :)  echo "Option -$OPTARG requires an argument." >&2; usage; exit 2 ;;
  esac
done
shift $((OPTIND-1))

# Validate DAYS is an integer
if ! [[ "$DAYS" =~ ^[0-9]+$ ]]; then
  echo "DAYS must be a non-negative integer (got: $DAYS)" >&2
  exit 2
fi

# Make sure archive dir exists
mkdir -p "$ARCHIVE_DIR"

(( VERBOSE )) && echo "SRC_DIR=$SRC_DIR ARCHIVE_DIR=$ARCHIVE_DIR DAYS=$DAYS MODE=$MODE FORCE=$FORCE"
echo "Archiving logs from $SRC_DIR -> $ARCHIVE_DIR (mode=$MODE)"

# Find command (age-filtered or forced)
if (( FORCE )); then
  FIND_CMD=(find "$SRC_DIR" -type f -name "*.log" -print0)
else
  FIND_CMD=(find "SRC_DIR" -type f -name "*.log" -mytime +"$DAYS" -print0)
fi

# Main loop (null-safe, atomic archive, then remove)
  # Iterate files safely (null-delimited)
"${FIND_CMD[@]}" | while IFS= read -r -d '' f; do
  (( VERBOSE )) && echo "Found: $f"
  base="$(basename "$f")"
  stamp="$(date +%F)"
  dest="$ARCHIVE_DIR/$base.$stamp.tar.gz"
  tmp="$dest.partial"

  if [[ "$MODE" == "run" ]]; then
    # Write tarball to a temp name first, then move it into place (atomic-ish)
    tar -C "$(dirname "$f")" -czf "$tmp" "$base"
    mv -f "$tmp" "$dest"
    rm -f -- "$f"
    echo "Archived: $f -> $dest"
  else
    echo "DRY RUN: would archive $f -> $dest"
  fi
done

echo "Done."
