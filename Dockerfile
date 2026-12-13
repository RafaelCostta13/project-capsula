FROM ruby:3.4.13-slim AS video-probe
RUN apt-get update -qq && apt-get install -y --no-install-recommends build-essential ca-certificates curl xz-utils libseccomp-dev \
    && rm -rf /var/lib/apt/lists/*
WORKDIR /build
COPY infrastructure/media/probe-sandbox.c .
RUN set -eu; \
    version=7.1.4; \
    curl --fail --location --silent --show-error "https://ffmpeg.org/releases/ffmpeg-${version}.tar.xz" -o ffmpeg.tar.xz; \
    printf '%s  %s\n' 71f4aac3573ed9060489cb62526a6c7dda815ae10993789611acd7be9fa9fbf4 ffmpeg.tar.xz | sha256sum -c -; \
    tar -xJf ffmpeg.tar.xz; \
    mkdir /output; \
    cc -Wall -Wextra -Werror -O2 -static -o /output/capsule-video-probe probe-sandbox.c -lseccomp; \
    cd "ffmpeg-${version}"; \
    ./configure --disable-autodetect --disable-everything --disable-network --disable-doc --disable-debug \
      --disable-ffmpeg --disable-ffplay --disable-avdevice --disable-avfilter --disable-swscale --disable-swresample \
      --disable-x86asm --enable-protocol=fd --enable-demuxer=mov,matroska --extra-ldflags=-static; \
    make -j2 ffprobe; \
    install -m 0755 ffprobe /output/capsule-ffprobe; \
    install -m 0644 COPYING.LGPLv2.1 /output/FFmpeg-LGPL; \
    ffprobe=./ffprobe; "$ffprobe" -version

FROM ruby:3.4.13-slim AS cover-decoder
ARG TARGETARCH
RUN apt-get update -qq && apt-get install -y --no-install-recommends ca-certificates curl xz-utils \
    && rm -rf /var/lib/apt/lists/*
RUN set -eu; \
    case "$TARGETARCH" in \
      amd64) platform=x64; checksum=9da5db92b9dfb1d4012b361e94a01809e39e9e6e2f5d605aefff48287b1b5171 ;; \
      arm64) platform=arm64; checksum=2579642d024d645929cd0a94902d23b52f3dae054e6ed86159421f44a3a508d7 ;; \
      *) exit 1 ;; \
    esac; \
    version=7.1.2-37; \
    archive="ImageMagick-${version}-portable-Q8-linux-${platform}"; \
    curl --fail --location --silent --show-error "https://github.com/ImageMagick/ImageMagick/releases/download/${version}/${archive}.tar.xz" -o /tmp/decoder.tar.xz; \
    printf '%s  %s\n' "$checksum" /tmp/decoder.tar.xz | sha256sum -c -; \
    mkdir -p /opt/capsule-decoder; \
    tar -xJf /tmp/decoder.tar.xz -C /opt/capsule-decoder --strip-components=1 "$archive/bin/magick" "$archive/LICENSE"
FROM ruby:3.4.13-slim AS gems
WORKDIR /rails
RUN apt-get update -qq && apt-get install -y --no-install-recommends build-essential git libpq-dev && rm -rf /var/lib/apt/lists/* \
    && groupadd --gid 10001 capsule && useradd --uid 10001 --gid 10001 --create-home capsule
ENV BUNDLE_FROZEN=true
COPY Gemfile Gemfile.lock .ruby-version ./
RUN bundle install
FROM ruby:3.4.13-slim
WORKDIR /rails
RUN apt-get update -qq && apt-get install -y --no-install-recommends git libpq5 libgomp1 && rm -rf /var/lib/apt/lists/* \
    && groupadd --gid 10001 capsule && useradd --uid 10001 --gid 10001 --create-home capsule
ENV BUNDLE_FROZEN=true
COPY --from=video-probe /output/capsule-video-probe /usr/local/bin/capsule-video-probe
COPY --from=video-probe /output/capsule-ffprobe /usr/local/libexec/capsule-ffprobe
COPY --from=video-probe /output/FFmpeg-LGPL /usr/local/share/licenses/ffmpeg/COPYING.LGPLv2.1
COPY --from=gems /usr/local/bundle /usr/local/bundle
COPY --from=cover-decoder /opt/capsule-decoder/bin/magick /usr/local/bin/magick
COPY --from=cover-decoder /opt/capsule-decoder/LICENSE /usr/local/share/licenses/imagemagick/LICENSE
COPY --chown=capsule:capsule . .
RUN chown capsule:capsule /rails \
    && install -d -o capsule -g capsule -m 0700 /var/lib/capsule-thumbnails/private \
    && install -d -o capsule -g capsule -m 0755 /var/lib/capsule-thumbnails/public
USER capsule
CMD ["bundle", "exec", "puma", "-C", "config/puma.rb"]
