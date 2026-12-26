# reverb-g2 headset test image. Binaries come prebuilt from make-context.sh (Debian 13, same as this base).
# No network, no GPU libraries inside: the NVIDIA driver files are injected by CDI at run time.
FROM debian:trixie-slim@sha256:8aa5a7bf5a1955bddbe7d74fcdd0b91ab30e74362a8b73af672b0481b35b44a0
RUN apt-get update && apt-get install -y --no-install-recommends \
      libavcodec61 libavformat61 libavutil59 libswresample5 libdbus-1-3 libegl1 libglx0 libepoxy0 libfmt10 \
      libhidapi-libusb0 libjpeg62-turbo liblz4-1 libpng16-16t64 libpulse0 libsdl2-2.0-0 libsystemd0 libtbb12 \
      libudev1 libusb-1.0-0 libvulkan1 libx11-6 libx11-xcb1 libxcb1 libxcb-randr0 libxext6 libxxf86vm1 \
      libyaml-cpp0.8 libzstd1 libopencv-calib3d410 libopencv-core410 libopencv-features2d410 \
      libopencv-imgcodecs410 libopencv-imgproc410 libopencv-video410 \
      python3-minimal x11-xserver-utils \
 && rm -rf /var/lib/apt/lists/* && useradd -u 10099 -M -d /data vr
COPY vr/ /opt/vr/
ENV LD_LIBRARY_PATH=/opt/vr/lib XR_RUNTIME_JSON=/opt/vr/monado.json XDG_RUNTIME_DIR=/run/vr HOME=/data
USER vr
WORKDIR /data
ENTRYPOINT ["/opt/vr/vr.sh"]
