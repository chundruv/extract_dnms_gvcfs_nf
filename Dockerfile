# Dockerfile to layer AWS CLI v2 on top of lifebitai/bcftools.
#
# Only needed if `lifebitai/bcftools:1.10.2` does NOT already include `aws`
# on PATH. Test the base image first:
#
#   docker run --rm lifebitai/bcftools:1.10.2 which aws
#
# If that prints a path, you don't need this. If it fails, build & push:
#
#   docker build -t <your-registry>/bcftools-aws:1.10.2 .
#   docker push <your-registry>/bcftools-aws:1.10.2
#
# Then update process.container in nextflow.config to your new image.

FROM lifebitai/bcftools:1.10.2

USER root

RUN apt-get update \
 && apt-get install -y --no-install-recommends curl unzip ca-certificates \
 && curl -fsSL "https://awscli.amazonaws.com/awscli-exe-linux-x86_64.zip" -o /tmp/awscli.zip \
 && unzip -q /tmp/awscli.zip -d /tmp \
 && /tmp/aws/install \
 && rm -rf /tmp/aws /tmp/awscli.zip \
 && apt-get clean \
 && rm -rf /var/lib/apt/lists/*

# Sanity check at build time
RUN aws --version && bgzip --version | head -1
