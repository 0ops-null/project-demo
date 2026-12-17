FROM fluentd:v1.19.4-debian-1.0


USER root

RUN apt-get update && \
    apt-get install -y --no-install-recommends \
        build-essential=12.12 \
        ruby-dev=1:3.3+b1 && \
    rm -rf /var/lib/apt/lists/*

RUN fluent-gem install fluent-plugin-elasticsearch && \
    fluent-gem install fluent-plugin-kubernetes_metadata_filter && \
    fluent-gem install fluent-plugin-multi-format-parser

USER 1000