#!/bin/bash
# make-context.sh <out dir>: gather the prebuilt binaries for the image from the build trees under T.
# T must hold monado/build, openxr/build (hello_xr and the loader), basalt-base/build-v3 (df6e970 with the series of commit
# cba4d2f) and basalt-port/build-v3 (the current series); PHOTO is any equirectangular JPEG.
set -eu
T=${T:?set T to the folder with the build trees, see the header}; H=$(cd "$(dirname "$0")" && pwd); O=$1; rm -rf "$O/vr"; mkdir -p "$O/vr"/{lib,cfg,basalt-old,basalt-new}
cp "$H/Dockerfile" "$O/"; cp "$H/vr.sh" "$H/timing.py" "$H/panelstat.py" "$O/vr/"
B=$T/monado/build/src/xrt/targets; cp "$B/service/monado-service" "$B/cli/monado-cli" "$B/openxr/libopenxr_monado.so" "$O/vr/"
cp "$T/openxr/build/src/tests/hello_xr/hello_xr" "$O/vr/"; cp -L "$T/openxr/build/src/loader/libopenxr_loader.so.1" "$O/vr/lib/"
cp -L "$T/basalt-base/build-v3/libbasalt.so" "$O/vr/basalt-old/"; cp -L "$T/basalt-port/build-v3/libbasalt.so" "$O/vr/basalt-new/"
cp "$H/../scripts/basalt-g2-config.json" "$O/vr/cfg/new.json"
grep -v 'optical_flow_min_update\|vio_min_cost_decrease' "$O/vr/cfg/new.json" | sed 's/\("config.mapper_lm_lambda_max": 1000.0\),/\1/' >"$O/vr/cfg/old.json"
python3 -m json.tool "$O/vr/cfg/old.json" >/dev/null
cp "${PHOTO:?set PHOTO to an equirectangular JPEG}" "$O/vr/scene.jpg"   # hello_xr exits at once without its photo
printf '{"file_format_version":"1.0.0","runtime":{"name":"Monado","library_path":"/opt/vr/libopenxr_monado.so"}}\n' >"$O/vr/monado.json"
g++ -O2 -std=c++17 -I"$T/openxr/include" -I"$T/openxr/build/include" "$H/posepoll.cpp" -o "$O/vr/posepoll" "$O/vr/lib/libopenxr_loader.so.1"
g++ -O2 -std=c++17 -I"$T/basalt-port/thirdparty/vit" $(pkg-config --cflags opencv4) "$H/vitlive.cpp" -o "$O/vr/vitlive" -lopencv_imgcodecs -lopencv_core -ldl -pthread
strip --strip-unneeded "$O"/vr/{monado-service,monado-cli,libopenxr_monado.so,hello_xr} "$O"/vr/basalt-*/libbasalt.so
chmod 755 "$O"/vr/{vr.sh,posepoll,vitlive,hello_xr,monado-service,monado-cli}
(cd "$O" && find vr Dockerfile -type f | sort | xargs sha256sum >SHA256SUMS); du -sh "$O"
{ for r in monado openxr basalt-base basalt-port; do echo "$r $(git -C "$T/$r" rev-parse HEAD) tree $(git -C "$T/$r" rev-parse HEAD^{tree})"; done; } | tee "$O/COMMITS"
