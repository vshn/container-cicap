FROM ubuntu:26.04@sha256:a8417def3fc37c2d8cf513fe69ef871d415a45a27847779fae461c5047710edd AS builder

RUN apt-get update && \
    DEBIAN_FRONTEND=noninteractive apt-get install -y autoconf curl build-essential git clamav clamav-daemon libarchive-dev libatomic1 libtool

WORKDIR /tmp
# renovate: datasource=github-tags depName=c-icap/c-icap-server
ENV C_ICAP_VERSION=0.6.5

RUN curl -L -o "c-icap.tar.gz" "https://github.com/c-icap/c-icap-server/archive/refs/tags/C_ICAP_${C_ICAP_VERSION}.tar.gz" && \
    mkdir c-icap && \
    tar -xzf c-icap.tar.gz --strip-components=1 -C c-icap && \
    cd c-icap && \
    chmod +x RECONF && \
    ./RECONF && \
    automake && \
    ./configure --prefix=/usr/local/c-icap --enable-large-files && \
    make && make install

# renovate: datasource=github-tags depName=darold/squidclamav
ENV SQUIDCLAMAV_VERSION=7.5
# Commit 79c54f2 (PR #75: force Content-Disposition on multipart) is not in any release tag yet.
# Revert to a tagged release + renovate github-tags marker once upstream ships it.
ENV SQUIDCLAMAV_COMMIT=79c54f2c020a75f4075ed574a3bb0e64ddf434cf

RUN git clone https://github.com/darold/squidclamav squidclamav && \
    cd squidclamav && \
    git checkout "$SQUIDCLAMAV_COMMIT" && \
    ./configure --prefix=/usr/local/squidclamav --with-c-icap=/usr/local/c-icap && \
    make && make install

FROM ubuntu:26.04@sha256:a8417def3fc37c2d8cf513fe69ef871d415a45a27847779fae461c5047710edd AS server

RUN apt-get update && \
    DEBIAN_FRONTEND=noninteractive apt-get install -y libarchive13 libatomic1 netcat-openbsd gettext && \
    apt-get clean && \
    rm -rf /var/lib/apt/lists/*

COPY --from=builder /usr/local/c-icap /usr/local/c-icap
COPY --from=builder /usr/local/squidclamav /usr/local/squidclamav

RUN echo "/usr/local/c-icap/lib" > /etc/ld.so.conf.d/c-icap.conf && ldconfig
ENV PATH="/usr/local/c-icap/bin:${PATH}"

COPY config/c-icap.conf /usr/local/c-icap/etc/c-icap.conf.template
COPY config/squidclamav.conf /usr/local/c-icap/etc/squidclamav.conf.template

RUN mkdir -p /run/c-icap && \
    chgrp -R 0 /run/c-icap /usr/local/c-icap/etc && \
    chmod -R g=u /run/c-icap /usr/local/c-icap/etc

ENV CLAMD_MAXSIZE=5M
ENV CLAMD_HOST=clamav
ENV CLAMD_PORT=3310
ENV CLAMD_TIMEOUT=1
ENV CLAMD_ENABLE_LIBARCHIVE=0
ENV CLAMD_BANMAXSIZE=2M
ENV SQUIDCLAMAV_ADDITIONAL_CONFIG=""
ENV C_ICAP_ADDITIONA_CONFIG=""

COPY --chmod=0755 entrypoint.sh /entrypoint.sh

EXPOSE 1344

ENTRYPOINT ["/entrypoint.sh"]
CMD ["-N", "-S", "-d", "5"]
