# Copyright 2026 Gentoo Authors
# Distributed under the terms of the GNU General Public License v2

EAPI=8

inherit cmake desktop xdg

DESCRIPTION="Vector editor and job preparation for GRBL laser engravers (LightBurn-like)"
HOMEPAGE="https://sourcecraft.dev/alexkorukin/openengrave"

# Upstream publishes no release tarballs from GitHub (release flow builds CI
# artifacts only). SourceCraft serves a tag-referenced source archive through its
# archive API (rev=tag:<PV>), which is the release snapshot source.
OE_COMMIT="cc68860ec4dd18ba9f48ad6bc84051421e95c65a"
SRC_URI="https://sourcecraft.dev/api/archive/alexkorukin/${PN}?rev=tag%3A${PV}&format=tar.gz -> ${P}.tar.gz"
S="${WORKDIR}/alexkorukin-openengrave-${OE_COMMIT:0:7}"

# libdxfrw is shipped bundled: the tag archive does not ship third_party/libdxfrw
# (only empty clipper2 + roboto dirs), so Gentoo pours the sourcecraft snapshot
# (rev openengrave-pin-d68fb1e, tree d68fb1ed — the same upstream-style
# shared_ptr API converter/dxf_importer.cpp already uses, no API shim needed)
# into third_party/libdxfrw from SRC_URI in src_prepare, so cmake/libdxfrw.cmake
# takes its bundled-source path (FetchContent then never triggered).
LIBDXFRW_TAG="openengrave-pin-d68fb1e"
SRC_URI+=" https://sourcecraft.dev/api/archive/alexkorukin/libdxfrw?rev=${LIBDXFRW_TAG}&format=tar.gz -> libdxfrw-${LIBDXFRW_TAG}.tar.gz"

LICENSE="Apache-2.0 GPL-3+ Boost-1.0 BSL-1.0"
SLOT="0"
KEYWORDS="~amd64"

IUSE="test"
RESTRICT="!test? ( test )"

BDEPEND="
dev-qt/qttools:6[linguist]
sci-mathematics/clipper2:0/2
test? ( >=dev-cpp/catch-3 )
"

RDEPEND="
dev-qt/qtbase:6[gui,network,widgets]
dev-qt/qtsvg:6
dev-qt/qtserialport:6
sci-mathematics/clipper2:0/2
"

PATCHES=(
    "${FILESDIR}"/openengrave-1.5.0-system-clipper2.patch
    "${FILESDIR}"/openengrave-1.5.0-system-catch2.patch
    "${FILESDIR}"/openengrave-1.5.0-warp-stale-snapshot.patch
)

DOCS=( README.md PLAN.md LICENSE THIRD-PARTY-NOTICES.md CONTRIBUTING.md )

src_prepare() {
cmake_src_prepare

# third_party/libdxfrw is NOT shipped in the tag archive (only empty clipper2
# + roboto dirs), so populate it from the SRC_URI sourcecraft snapshot (rev
# openengrave-pin-d68fb1e, tree d68fb1ed — the same upstream-style shared_ptr
# API converter/dxf_importer.cpp already uses, no API shim needed).
# cmake/libdxfrw.cmake takes its bundled-source path once
# third_party/libdxfrw/src/libdxfrw.h exists (FetchContent path is not taken).
# The archive root is alexkorukin-libdxfrw-<rev:7>, not libdxfrw-${LIBDXFRW_TAG},
# so locate the unpacked dir by glob.
local libdxfrw_src
libdxfrw_src=$(find "${WORKDIR}" -maxdepth 1 -type d -name 'alexkorukin-libdxfrw-*' | head -n1) \
|| die "codelibs/libdxfrw snapshot not found in WORKDIR"
[[ -n ${libdxfrw_src} ]] || die "codelibs/libdxfrw snapshot not unpacked (expected ${WORKDIR}/alexkorukin-libdxfrw-*)"
rm -rf "${S}/third_party/libdxfrw" || die "Failed to drop upstream libdxfrw submodule"
cp -a "${libdxfrw_src}" "${S}/third_party/libdxfrw" \
|| die "Failed to install bundled libdxfrw source"
}

src_configure() {
# Upstream defaults: GUI on (libs/ui, app, oe-dxf-convert), tests and the
# hardware-stand runner off. The release preset mirrors this.
#
# Gentoo: use the system sci-mathematics/clipper2:0/2 instead of the bundled
# submodule/FetchContent; cmake/clipper2.cmake (system-clipper2 patch) uses
# find_path/find_library + an IMPORTED Clipper2 target instead of add_subdirectory.
# Catch2 v3 (tests, BSL-1.0) comes from the system dev-cpp/catch:3
# (OE_SYSTEM_CATCH2=ON -> find_package) so src_test stays offline; no vendored
# catch2 distfile or FetchContent (git.sourcecraft.dev, #68) is needed. The two
# switches are passed only when tests are built: they are declared in
# tests/CMakeLists.txt, which is add_subdirectory'd only when OE_ENABLE_TESTS=ON;
# passing them unconditionally makes cmake warn about unused variables (USE=-test).
local mycmakeargs=(
    -DOE_BUILD_GUI=ON
    -DOE_ENABLE_TESTS=$(usex test ON OFF)
    -DOE_BUILD_STAND_RUNNER=OFF
    -DOE_SYSTEM_CLIPPER2=ON
)
# OE_SYSTEM_CATCH2/OE_BUNDLED_CATCH2 live in tests/CMakeLists.txt (only parsed
# when OE_ENABLE_TESTS=ON); pass them only when the tests dir is actually built.
if use test; then
    mycmakeargs+=(
        -DOE_SYSTEM_CATCH2=ON
        -DOE_BUNDLED_CATCH2=OFF
    )
fi
cmake_src_configure
}

src_test() {
# The emerge sandbox has no X11 display: Qt's default xcb platform plugin
# cannot initialize there (no DISPLAY; libqxcb also leans on libxcb-cursor),
# QGuiApplication aborts with SIGABRT before the first assert (oe_core
# test_text:213 text shaping, etc.) and ctest reports "Subprocess aborted"
# instead of a real verdict. dev-qt/qtbase:6 ships libqoffscreen.so — force
# the headless platform for the whole suite (an explicit user override wins).
export QT_QPA_PLATFORM="${QT_QPA_PLATFORM:-offscreen}"
# Guard the suite (Qt offscreen event-loop tests and converter fuzz roundtrip)
# from hanging the sandbox indefinitely (oe_framing_ops ~53s, oe_converter
# fuzz cases can loop); --timeout fails a stuck test instead of blocking.
ctest --test-dir "${BUILD_DIR}" --timeout 600 --output-on-failure -j 1
}

src_install() {
# Upstream ships no CMake install rules; install the runtime by hand.
# Binaries land in CMAKE_BINARY_DIR (CMAKE_RUNTIME_OUTPUT_DIRECTORY).
dobin "${BUILD_DIR}/OpenEngrave"
dobin "${BUILD_DIR}/oe-dxf-convert"

# Desktop integration (upstream ships a template for the AppImage).
domenu "${S}/ops/appimage/openengrave.desktop"

# Icon: scalable SVG + 256x256 PNG into hicolor (desktop uses Icon=openengrave).
insinto /usr/share/icons/hicolor/scalable/apps
doins "${S}/ops/icons/openengrave.svg"

insinto /usr/share/icons/hicolor/256x256/apps
doins "${S}/ops/icons/png/app-256.png"

einstalldocs
}

pkg_postinst() {
xdg_desktop_database_update
xdg_icon_cache_update
}

pkg_postrm() {
xdg_desktop_database_update
xdg_icon_cache_update
}
