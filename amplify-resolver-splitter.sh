#!/bin/bash
##########################################################################################
# Business Compass LLC All Rights Reserved 2007-2025
# https://businesscompassllc.com
# +1 (973) 638-2228
# PO Box 564, Mt. Freedom, NJ 07970 USA
#
# Licensed under the MIT License. See LICENSE file in the project root for license information.
# No warranty implied. Use at your own risk.
#
############################################################################################
#
# amplify-resolver-splitter.sh
#
# Combined CLI script to:
# 1. Compile Amplify GraphQL schema
# 2. Generate transform.conf.json with stack mappings for all resolvers
# 3. Run `amplify push`
#
# Features:
# - Auto-detects PROJECT_DIR (defaults to current directory)
# - Auto-detects API_NAME when only one API is present
# - Logs all operations to a log file
#
# Applies to: Amplify Gen 1
#
##########################################################################################

set -euo pipefail

########################################
# DEFAULT CONFIGURATION
########################################

# Defaults (can be overridden by CLI args or env vars)
PROJECT_DIR="${PROJECT_DIR:-$(pwd)}"
API_NAME="${API_NAME:-}"
LOG_FILE="${LOG_FILE:-"$PROJECT_DIR/amplify-resolver-splitter.log"}"

########################################
# UTILITY FUNCTIONS
########################################

print_usage() {
  cat <<EOF
Usage: $(basename "$0") [options]

Options:
  -p, --project-dir <dir>   Root directory of your Amplify project
                            (default: current directory)
  -a, --api-name <name>     Name of the Amplify API (folder under amplify/backend/api/)
                            (default: auto-detect if only one API exists)
  -l, --log-file <path>     Path to log file
                            (default: \$PROJECT_DIR/amplify-resolver-splitter.log)
  -h, --help                Show this help message and exit

Examples:
  $(basename "$0")
  $(basename "$0") -p ~/projects/my-app
  $(basename "$0") -p ~/projects/my-app -a myapi
EOF
}

log() {
  local ts msg
  ts="$(date +"%Y-%m-%dT%H:%M:%S")"
  msg="[$ts] $*"
  echo "$msg" | tee -a "$LOG_FILE"
}

########################################
# ARGUMENT PARSING
########################################

while [[ $# -gt 0 ]]; do
  case "$1" in
    -p|--project-dir)
      PROJECT_DIR="$2"
      shift 2
      ;;
    -a|--api-name)
      API_NAME="$2"
      shift 2
      ;;
    -l|--log-file)
      LOG_FILE="$2"
      shift 2
      ;;
    -h|--help)
      print_usage
      exit 0
      ;;
    *)
      echo "Unknown option: $1"
      print_usage
      exit 1
      ;;
  esac
done

########################################
# INITIAL LOG SETUP
########################################

# Ensure log directory exists
mkdir -p "$(dirname "$LOG_FILE")"

log "============================================================"
log "Starting amplify-resolver-splitter"
log "PROJECT_DIR = $PROJECT_DIR"
log "API_NAME    = ${API_NAME:-"(auto-detect)"}"
log "LOG_FILE    = $LOG_FILE"

########################################
# SAFETY CHECKS
########################################

if [ ! -d "$PROJECT_DIR" ]; then
  log "ERROR: PROJECT_DIR does not exist: $PROJECT_DIR"
  exit 1
fi

if [ ! -d "$PROJECT_DIR/amplify" ]; then
  log "ERROR: No 'amplify' directory found under PROJECT_DIR: $PROJECT_DIR"
  exit 1
fi

########################################
# AUTO-DETECT API_NAME (IF NEEDED)
########################################

if [ -z "$API_NAME" ]; then
  API_ROOT="$PROJECT_DIR/amplify/backend/api"

  if [ ! -d "$API_ROOT" ]; then
    log "ERROR: amplify/backend/api directory not found under PROJECT_DIR."
    exit 1
  fi

  # Get list of directories (APIs)
  mapfile -t api_dirs < <(find "$API_ROOT" -maxdepth 1 -mindepth 1 -type d -printf "%f\n")

  if [ "${#api_dirs[@]}" -eq 0 ]; then
    log "ERROR: No APIs found under $API_ROOT. Set API_NAME explicitly with -a."
    exit 1
  elif [ "${#api_dirs[@]}" -gt 1 ]; then
    log "ERROR: Multiple APIs detected: ${api_dirs[*]}"
    log "Please specify which API to use with -a <api-name>."
    exit 1
  else
    API_NAME="${api_dirs[0]}"
    log "Auto-detected API_NAME = $API_NAME"
  fi
fi

########################################
# DERIVED PATHS
########################################

STACKS_DIR="$PROJECT_DIR/amplify/backend/api/$API_NAME/build/stacks"
TRANSFORM_FILE="$PROJECT_DIR/amplify/backend/api/$API_NAME/transform.conf.json"
TEMP_FILE="/tmp/amplify_resolver_stack_files_$$.txt"

log "STACKS_DIR     = $STACKS_DIR"
log "TRANSFORM_FILE = $TRANSFORM_FILE"

########################################
# STEP 1: Compile GraphQL API
########################################

log "Changing to project directory: $PROJECT_DIR"
cd "$PROJECT_DIR"

log "Running: amplify api gql-compile"
if ! amplify api gql-compile >>"$LOG_FILE" 2>&1; then
  log "ERROR: 'amplify api gql-compile' failed. Check the log file for details."
  exit 1
fi

if [ ! -d "$STACKS_DIR" ]; then
  log "ERROR: Stacks directory not found: $STACKS_DIR"
  log "Make sure API_NAME is correct."
  exit 1
fi

########################################
# STEP 2: Generate transform.conf.json
########################################

log "Generating transform.conf.json from stacks in: $STACKS_DIR"

# Backup existing transform.conf.json if present
if [ -f "$TRANSFORM_FILE" ]; then
  backup="${TRANSFORM_FILE}.bak-$(date +"%Y%m%d%H%M%S")"
  cp "$TRANSFORM_FILE" "$backup"
  log "Existing transform.conf.json backed up to: $backup"
fi

# Initialize transform.conf.json
cat > "$TRANSFORM_FILE" <<EOF
{
  "Version": 5,
  "ElasticsearchWarning": true,
  "StackMapping": {
EOF

# List stack template files
ls "$STACKS_DIR" > "$TEMP_FILE"

FIRST_ENTRY=true
TOTAL_RESOLVERS=0
TOTAL_STACK_FILES=0

while IFS= read -r filename; do
  case "$filename" in
    *.json) ;;
    *) continue ;;
  esac

  TOTAL_STACK_FILES=$((TOTAL_STACK_FILES + 1))
  filepath="$STACKS_DIR/$filename"
  filename_without_ext="${filename%.json}"

  # Extract resolver resource names like:
  # GetXResolver, ListXResolver, CreateXResolver, UpdateXResolver, DeleteXResolver
  mapfile -t matches < <(grep -o -E "(Get|List|Create|Update|Delete)[A-Za-z]+Resolver" "$filepath" | sort -u || true)

  for match in "${matches[@]}"; do
    if [ -z "$match" ]; then
      continue
    fi

    if [ "$FIRST_ENTRY" = true ]; then
      FIRST_ENTRY=false
      echo "    \"$match\": \"$filename_without_ext\"" >> "$TRANSFORM_FILE"
    else
      echo "    ,\"$match\": \"$filename_without_ext\"" >> "$TRANSFORM_FILE"
    fi

    TOTAL_RESOLVERS=$((TOTAL_RESOLVERS + 1))
  done

done < "$TEMP_FILE"

# Close JSON
cat >> "$TRANSFORM_FILE" <<EOF
  }
}
EOF

rm -f "$TEMP_FILE"

log "transform.conf.json created at: $TRANSFORM_FILE"
log "Total stack files scanned : $TOTAL_STACK_FILES"
log "Total resolvers mapped    : $TOTAL_RESOLVERS"

if [ "$TOTAL_RESOLVERS" -eq 0 ]; then
  log "WARNING: No resolvers were detected. Check if your build/stacks files contain resolver resources."
fi

########################################
# STEP 3: Run amplify push
########################################

log "Running: amplify push -y"
if ! amplify push -y >>"$LOG_FILE" 2>&1; then
  status=$?
  log "ERROR: 'amplify push' failed with status $status. Check the log file for details."
  exit $status
fi

log "SUCCESS: Resolvers split into stacks and 'amplify push' completed successfully."
log "Business Compass LLC All Rights Reserved 2007-2025"
log "============================================================"
