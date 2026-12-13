FROM chrislusf/seaweedfs:4.57

RUN apk add --no-cache socat jq
COPY run.sh /usr/local/bin/capsule-storage
USER seaweed
ENTRYPOINT ["/bin/sh", "/usr/local/bin/capsule-storage"]
