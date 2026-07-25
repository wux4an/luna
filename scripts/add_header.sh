#!/bin/bash

# add-header.sh - Add Luna file header to source files
# Usage: ./add-header.sh path/to/file.c "Description here"

if [[ $# -lt 2 ]]; then
    echo "Usage: $0 <file_path> <description>"
    exit 1
fi

FILE="$1"
DESC="$2"

if [[ ! -f "$FILE" ]]; then
    echo "Error: File not found: $FILE"
    exit 1
fi

RELPATH="luna/${FILE#./}"

# Check if cowsay exists
if ! command -v cowsay &> /dev/null; then
    echo "Error: cowsay not found. Install it or use PATH."
    exit 1
fi

# Create header content for cowsay
COWSAY_TEXT="$RELPATH

$DESC

License: MPL 2.0

Copyright (c) $(date +"%Y") wux4an"

# Generate cowsay with small font
COWSAY_OUTPUT=$(echo "$COWSAY_TEXT" | cowsay -f small)

# Convert to C comment
HEADER="/*"
while IFS= read -r line; do
    HEADER="$HEADER"$'\n'" * $line"
done <<< "$COWSAY_OUTPUT"
HEADER="$HEADER"$'\n'" */"

# Remove old header if exists
TEMP=$(mktemp)
if head -1 "$FILE" | grep -q "^/\*"; then
    sed -n '/^\s*\*\/$/,$ p' "$FILE" | tail -n +2 > "$TEMP"
else
    cp "$FILE" "$TEMP"
fi

# Prepend new header
{
    echo "$HEADER"
    echo ""
    cat "$TEMP"
} > "$FILE"

rm "$TEMP"

echo "✓ Header added to $FILE"
