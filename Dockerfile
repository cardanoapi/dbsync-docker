ARG DBSYNC_TAG
# cardano-playground commit that the network configs are taken from.
# Newer configs can be unreadable for older db-sync versions, so move it together with DBSYNC_TAG.
ARG PLAYGROUND_REF=cdb9928891c419ba5fd48b6ac42b749575858351

FROM alpine:latest AS json_update

# Install necessary build dependencies, including autoconf and libtool
RUN apk add --no-cache \
    gcc \
    musl-dev \
    make \
    wget \
    libc-dev \
    zlib-dev \
    git \
    autoconf \
    automake \
    libtool

# Install jansson from source
RUN git clone https://github.com/akheron/jansson.git /jansson && \
    cd /jansson && \
    autoreconf -i && \
    ./configure && \
    make && \
    make install && \
    cd .. && \
    rm -rf /jansson

# Set the working directory inside the container
WORKDIR /app

# Copy the C program into the container
COPY ./json_merge/update_json.c .

# Compile the C program statically using musl-gcc
RUN gcc -o update_json update_json.c -ljansson -static

# Step 2: Config Stage to fetch environment files
FROM --platform=$BUILDPLATFORM ubuntu:24.04 AS config
ARG PLAYGROUND_REF
RUN apt-get update && apt-get install -y git \
    && git init -q cardano-playground \
    && cd cardano-playground \
    && git remote add origin https://github.com/input-output-hk/cardano-playground.git \
    && git sparse-checkout set docs/environments \
    && git fetch -q --depth 1 --filter=blob:none origin "${PLAYGROUND_REF}" \
    && git checkout -q FETCH_HEAD

# Step 3: Final Stage
# Declare ARG before FROM to allow its use in FROM
FROM ghcr.io/intersectmbo/cardano-db-sync:${DBSYNC_TAG}
COPY --from=json_update /app/update_json /bin/update_json
COPY --from=config /cardano-playground/docs/environments /environments
COPY ./entrypoint.sh /
ENTRYPOINT ["/bin/bash", "-e", "/entrypoint.sh"]