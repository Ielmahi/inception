FROM debian:bookworm

RUN apt-get update \
	&& apt-get install -y --no-install-recommends redis-server \
	&& rm -rf /var/lib/apt/lists/*

COPY conf/redis.conf /etc/redis/redis.conf

# Redis stays in the foreground as PID 1.
CMD ["redis-server", "/etc/redis/redis.conf"]
