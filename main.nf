#!/usr/bin/env nextflow

nextflow.enable.dsl=2

/*
 * Extract DNM candidate variants from DRAGEN joint-called gVCFs.
 *
 * Streams each gVCF directly from S3, prefilters lines containing `:DN:` in
 * the FORMAT column, then keeps any variant where at least one sample has
 * an informative DN value (i.e. DN != "." and DN != "Inherited"). For kept
 * variants, all trio samples (proband + parents) are emitted with selected
 * FORMAT fields.
 *
 * Inputs
 *   --input_list   Path to a text file with one gVCF location per line.
 *                  Lines may be either `s3://bucket/.../file.gvcf.gz` or a
 *                  FUSE-style path beginning with `filesystems/...` (which
 *                  is rewritten to `s3://...`).
 *
 * Outputs
 *   One `<sample>.txt` per input gVCF, published to `params.outdir`.
 */

params.input_list = null
params.outdir     = 'extracted'
params.publish_mode = 'copy'

if (!params.input_list) {
    exit 1, "ERROR: --input_list is required (path to a text file of gVCF paths)"
}

log.info """
=======================================================
 DNM extraction pipeline
=======================================================
 input_list : ${params.input_list}
 outdir     : ${params.outdir}
=======================================================
""".stripIndent()

process EXTRACT_DNM {

    tag { name }

    publishDir params.outdir, mode: params.publish_mode, overwrite: false

    input:
    val(fuse_path)

    output:
    path "${name}.txt"

    script:
    name = file(fuse_path).getName().replaceAll(/\.hard-filtered\.gvcf\.gz$/, '')
    s3_path = fuse_path.startsWith('s3://') ?
                fuse_path :
                fuse_path.replaceFirst(/^filesystems\//, 's3://')
    """
    set -euo pipefail

    extract_dnms.sh '${s3_path}' '${name}.txt'
    """
}

workflow {

    // Read the input list, trim whitespace, skip blank lines
    Channel
        .fromPath(params.input_list, checkIfExists: true)
        .splitText() { it.trim() }
        .filter { it && !it.startsWith('#') }
        | EXTRACT_DNM
}

workflow.onComplete {
    log.info """
    =======================================================
     Pipeline completed at : ${workflow.complete}
     Duration              : ${workflow.duration}
     Success               : ${workflow.success}
     Work dir              : ${workflow.workDir}
     Exit status           : ${workflow.exitStatus}
    =======================================================
    """.stripIndent()
}
