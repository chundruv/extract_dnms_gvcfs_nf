#!/usr/bin/env bash
#
# extract_dnms.sh
#
# Stream a single gVCF from S3, filter for DNM candidate variants, and emit
# one line per (variant, sample) with selected FORMAT fields.
#
# Usage: extract_dnms.sh <s3_path> <output_file>

set -euo pipefail

if [ "$#" -ne 2 ]; then
    echo "Usage: $0 <s3_path> <output_file>" >&2
    exit 64
fi

S3_PATH="$1"
OUT="$2"
TMPOUT="${OUT}.tmp"

# Sanity: the streaming approach needs `aws s3 cp` available
if ! command -v aws >/dev/null 2>&1; then
    echo "ERROR: aws CLI not found on PATH inside the container." >&2
    echo "       Use a container image that bundles awscli, or layer awscli onto" >&2
    echo "       lifebitai/bcftools. See README.md for a sample Dockerfile." >&2
    exit 127
fi

# Stream from S3, decompress, filter
# - The awk block parses the #CHROM header line once to capture sample names
# - !/:DN:/ drops the vast majority of records (reference blocks) cheaply
# - Variant-level keep: at least one sample must have DN != "." and != "Inherited"
# - Output: one line per sample for each kept variant (preserves trio context)
aws s3 cp "${S3_PATH}" - 2>/dev/null \
  | bgzip -cd 2>/dev/null \
  | LC_ALL=C awk -F'\t' -v OFS='\t' '
      /^#CHROM/ {
          for (i = 10; i <= NF; i++) sname[i - 9] = $i
          next
      }
      /^#/ { next }
      !/:DN:/ { next }
      $7 != "PASS" { next }
      $1 !~ /^chr([1-9]|1[0-9]|2[0-2])$/ { next }
      {
          # AC=1 filter
          ac = 0
          n_info = split($8, info, ";")
          for (j = 1; j <= n_info; j++) {
              if (info[j] ~ /^AC=/) { ac = substr(info[j], 4) + 0; break }
          }
          if (ac != 1) next

          # FORMAT field index
          n = split($9, fmt, ":")
          delete idx
          for (k = 1; k <= n; k++) idx[fmt[k]] = k
          if (!idx["DN"]) next

          # Row-level decision: does any sample have an informative DN?
          keep = 0
          for (s = 10; s <= NF; s++) {
              split($s, vals, ":")
              dn = vals[idx["DN"]]
              if (dn != "." && dn != "Inherited") { keep = 1; break }
          }
          if (!keep) next

          # Emit all samples for kept rows
          for (s = 10; s <= NF; s++) {
              split($s, vals, ":")
              print $1, $2, $4, $5, sname[s - 9],
                    vals[idx["MQ"]], vals[idx["FS"]], vals[idx["GT"]],
                    vals[idx["AF"]], vals[idx["DP"]], vals[idx["DN"]],
                    vals[idx["DQ"]], vals[idx["FT"]], vals[idx["GQ"]]
          }
      }' > "${TMPOUT}"

mv "${TMPOUT}" "${OUT}"
