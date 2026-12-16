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
export ANDROID_ARGS="is_debug=false rtc_include_tests=false rtc_build_examples=false rtc_build_tools=false use_custom_libcxx=false use_custom_libcxx_for_host=false treat_warnings_as_errors=false android_static_analysis=\"off\" rtc_rust=false"

# linux-arm64 is cross-compiled against a Debian bullseye arm64 sysroot
# (linux-x86_64 builds against the machine's own headers). Chromium's
# prebuilt one has libstdc++ 10, too old for us with use_custom_libcxx=false,
# so build it with Chromium's sysroot_creator.py taking libstdc++ 12 from
# bookworm (already in its apt sources), into the place install-sysroot.py
# would put it. The final link is against the target's own glibc/libstdc++
# (Ubuntu 22.04: glibc 2.35, libstdc++6 12), so the newer headers are fine.
LINUX_ARM64_ARGS="${LINUX_ARGS/use_sysroot=false/use_sysroot=true}"

build_arm64_sysroot() {
	local creator=build/linux/sysroot_scripts/sysroot_creator.py
	local dir=build/linux/debian_bullseye_arm64-sysroot

	sed -i 's/"bullseye": 10,/"bullseye": 12,/' $creator
	grep -q '"bullseye": 12,' $creator || {
		echo "sysroot_creator.py: can't set libstdc++ 12 for bullseye"
		exit 1
	}
	python3 $creator build arm64 || exit 1
	rm -rf $dir && mkdir -p $dir
	tar -xf out/sysroot-build/bullseye/debian_bullseye_arm64_sysroot.tar.xz -C $dir || exit 1
	ls -d $dir/usr/include/c++/12 || exit 1
}

# All targets by default, or only those given: build_linux.sh linux-arm64
TARGETS="$*"
if [ -z "$TARGETS" ]; then
	TARGETS="linux-x86_64 linux-arm64 android-i386 android-x86_64 android-armv7 android-arm64"
fi

for T in $TARGETS; do
	case $T in
	linux-x86_64)   ARGS="target_os=\"linux\" target_cpu=\"x64\" $LINUX_ARGS" ;;
	linux-arm64)    ARGS="target_os=\"linux\" target_cpu=\"arm64\" $LINUX_ARM64_ARGS"
	                build_arm64_sysroot ;;
	android-i386)   ARGS="target_os=\"android\" target_cpu=\"x86\" $ANDROID_ARGS" ;;
	android-x86_64) ARGS="target_os=\"android\" target_cpu=\"x64\" $ANDROID_ARGS" ;;
	android-armv7)  ARGS="target_os=\"android\" target_cpu=\"arm\" $ANDROID_ARGS" ;;
	android-arm64)  ARGS="target_os=\"android\" target_cpu=\"arm64\" $ANDROID_ARGS" ;;
	*) echo "unknown target: $T"; exit 1 ;;
	esac
	gn gen out/$T -args="$ARGS" || exit 1
	ninja -C out/$T || exit 1
done

popd > /dev/null
popd > /dev/null

