#!/bin/bash
set -euo pipefail

public_dir=${1:?Usage: sync-ftp-indexes.sh HUGO_PUBLIC_DIR [WORDPRESS_URL]}
wordpress_url=${2:-https://t5.shwchurch.org}

for directory in ejournal xinghua; do
	path="/wp-content/uploads/ftp/$directory/"
	destination="${public_dir%/}$path"
	mkdir -p "$destination"
	index=$(mktemp "${destination}.index.XXXXXX")

	if ! curl --fail --silent --show-error --location --retry 2 \
		--connect-timeout 10 --max-time 30 --output "$index" "${wordpress_url%/}$path" ||
		! grep -Fq "<title>Index of $path</title>" "$index"; then
		rm -f "$index"
		echo "[ERROR] Could not fetch the nginx directory index for $path" >&2
		exit 1
	fi

	chmod 644 "$index"
	mv -f "$index" "${destination}index.html"
done
