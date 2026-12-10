#! /bin/bash

SCRIPT_DIR=${BASH_SOURCE%/*}
. "$SCRIPT_DIR/version.sh"

if [ -e depot_tools ]; then
	pushd depot_tools >/dev/null
	git pull
	popd
else
	git clone https://chromium.googlesource.com/chromium/tools/depot_tools.git
fi

export PATH=$PATH:$PWD/depot_tools

if [ -e webrtc_checkout ]; then
	pushd webrtc_checkout/ >/dev/null
else
	mkdir webrtc_checkout
	pushd webrtc_checkout/ >/dev/null
	fetch --nohooks webrtc_android
fi

pushd src > /dev/null

git fetch origin "+refs/$WEBRTC_BRANCH:refs/remotes/$WEBRTC_BRANCH"
git checkout $WEBRTC_COMMIT

yes | gclient sync

for PATCH in ../../patch/*.patch; do 
  patch -p1 < $PATCH
done

. build/android/envsetup.sh 

export LINUX_ARGS="is_debug=false rtc_include_tests=false rtc_build_examples=false rtc_build_tools=false use_custom_libcxx=false use_custom_libcxx_for_host=false treat_warnings_as_errors=false is_clang=true use_sysroot=false rtc_rust=false"
gn gen out/linux-x86_64 -args="target_os=\"linux\" target_cpu=\"x64\" $LINUX_ARGS"
ninja -C out/linux-x86_64

export ANDROID_ARGS="is_debug=false rtc_include_tests=false rtc_build_examples=false rtc_build_tools=false use_custom_libcxx=false use_custom_libcxx_for_host=false treat_warnings_as_errors=false android_static_analysis=\"off\" rtc_rust=false"

gn gen out/android-i386 -args="target_os=\"android\" target_cpu=\"x86\" $ANDROID_ARGS"
ninja -C out/android-i386

gn gen out/android-x86_64 -args="target_os=\"android\" target_cpu=\"x64\" $ANDROID_ARGS"
ninja -C out/android-x86_64

gn gen out/android-armv7 -args="target_os=\"android\" target_cpu=\"arm\" $ANDROID_ARGS"
ninja -C out/android-armv7

gn gen out/android-arm64 -args="target_os=\"android\" target_cpu=\"arm64\" $ANDROID_ARGS"
ninja -C out/android-arm64

popd > /dev/null
popd > /dev/null

