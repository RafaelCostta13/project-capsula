FROM ruby:3.4.13-slim AS video-tools
RUN apt-get update -qq && apt-get install -y --no-install-recommends build-essential ca-certificates curl xz-utils libseccomp-dev libx264-dev pkg-config \
    && rm -rf /var/lib/apt/lists/*
WORKDIR /build
COPY infrastructure/media/probe-sandbox.c .
RUN set -eu; \
    version=7.1.5; \
    curl --fail --location --silent --show-error "https://ffmpeg.org/releases/ffmpeg-${version}.tar.xz" -o ffmpeg.tar.xz; \
    printf '%s  %s\n' de668509caf9e35e3cd162473441fdb29538c6d96ed080292b3cf9e6fc5d558f ffmpeg.tar.xz | sha256sum -c -; \
    tar -xJf ffmpeg.tar.xz; \
    mkdir /output; \
    cc -Wall -Wextra -Werror -O2 -static -o /output/capsule-video-probe probe-sandbox.c -lseccomp; \
    cc -Wall -Wextra -Werror -O2 -static -DVIDEO_PROCESSING -o /output/capsule-video-process probe-sandbox.c -lseccomp; \
    cd "ffmpeg-${version}"; \
    ./configure --disable-autodetect --disable-everything --disable-network --disable-doc --disable-debug \
      --disable-ffplay --disable-avdevice --disable-x86asm --enable-gpl --enable-libx264 --pkg-config-flags=--static \
      --enable-protocol=fd,file --enable-demuxer=mov,matroska --enable-muxer=mp4 \
      --enable-decoder=h264,hevc,vp8,vp9,aac,opus,vorbis,mp3,pcm_s16le,pcm_s24le \
      --enable-parser=h264,hevc,vp8,vp9,aac,opus,vorbis,mpegaudio \
      --enable-encoder=libx264,aac --enable-bsf=setts --enable-filter=scale,select,transpose,hflip,vflip,format,aformat,aresample,rotate \
      --extra-ldflags="-static -static-libgcc"; \
    make -j2 ffmpeg; \
    install -m 0755 ffmpeg /output/capsule-ffmpeg; \
    install -m 0644 COPYING.GPLv2 /output/FFmpeg-GPL; \
    install -m 0644 /usr/share/doc/libx264-dev/copyright /output/x264-copyright; \
    for codec in h264 hevc vp8 vp9 aac opus; do ./ffmpeg -hide_banner -decoders | grep -E " $codec +"; done; \
    for codec in libx264 aac; do ./ffmpeg -hide_banner -encoders | grep -E " $codec +"; done; \
    ./ffmpeg -hide_banner -demuxers | grep -E 'matroska,webm|mov,mp4'; \
    ./ffmpeg -hide_banner -muxers | grep -E ' mp4 '; \
    ./ffmpeg -version; \
    make distclean; \
    ./configure --disable-autodetect --disable-everything --disable-network --disable-doc --disable-debug \
      --disable-ffmpeg --disable-ffplay --disable-avdevice --disable-avfilter --disable-swscale --disable-swresample \
      --disable-x86asm --enable-protocol=fd --enable-demuxer=mov,matroska \
      --enable-decoder=h264,hevc,vp8,vp9,aac,opus,vorbis,mp3,pcm_s16le,pcm_s24le \
      --enable-parser=h264,hevc,vp8,vp9,aac,opus,vorbis,mpegaudio --extra-ldflags=-static; \
    make -j2 ffprobe; \
    install -m 0755 ffprobe /output/capsule-ffprobe; \
    install -m 0644 COPYING.LGPLv2.1 /output/FFmpeg-LGPL; \
    ./ffprobe -version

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
COPY --from=video-tools /output/capsule-video-probe /usr/local/bin/capsule-video-probe
COPY --from=video-tools /output/capsule-ffprobe /usr/local/libexec/capsule-ffprobe
COPY --from=video-tools /output/capsule-video-process /usr/local/bin/capsule-video-process
COPY --from=video-tools /output/capsule-ffmpeg /usr/local/libexec/capsule-ffmpeg
COPY --from=video-tools /output/FFmpeg-LGPL /usr/local/share/licenses/ffmpeg/COPYING.LGPLv2.1
COPY --from=video-tools /output/FFmpeg-GPL /usr/local/share/licenses/ffmpeg/COPYING.GPLv2
COPY --from=video-tools /output/x264-copyright /usr/local/share/licenses/x264/copyright
COPY --from=gems /usr/local/bundle /usr/local/bundle
COPY --from=cover-decoder /opt/capsule-decoder/bin/magick /usr/local/bin/magick
COPY --from=cover-decoder /opt/capsule-decoder/LICENSE /usr/local/share/licenses/imagemagick/LICENSE
COPY --chown=capsule:capsule . .
RUN chown capsule:capsule /rails \
    && install -d -o capsule -g capsule -m 0700 /var/lib/capsule-thumbnails/private \
    && install -d -o capsule -g capsule -m 0755 /var/lib/capsule-thumbnails/public
USER capsule
CMD ["bundle", "exec", "puma", "-C", "config/puma.rb"]
