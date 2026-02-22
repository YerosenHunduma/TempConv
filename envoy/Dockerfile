FROM --platform=linux/amd64 envoyproxy/envoy:v1.33-latest

COPY envoy.yaml /etc/envoy/envoy.yaml

EXPOSE 8080 9901

ENTRYPOINT ["/usr/local/bin/envoy", "-c", "/etc/envoy/envoy.yaml", "--log-level", "info"]
