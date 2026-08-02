FROM debian:bookworm

# TARGETARCH is provided by BuildKit (amd64 on the school machine, arm64 on an
# Apple Silicon Mac), so the same Dockerfile builds on both.
ARG TARGETARCH
ARG PORTAINER_VERSION=2.21.4

RUN apt-get update \
	&& apt-get install -y --no-install-recommends curl ca-certificates \
	&& rm -rf /var/lib/apt/lists/*

RUN curl -fsSL -o /tmp/portainer.tar.gz \
		"https://github.com/portainer/portainer/releases/download/${PORTAINER_VERSION}/portainer-${PORTAINER_VERSION}-linux-${TARGETARCH}.tar.gz" \
	&& tar -xzf /tmp/portainer.tar.gz -C /opt \
	&& rm /tmp/portainer.tar.gz

CMD ["/opt/portainer/portainer", "--data", "/data", "--http-enabled"]
