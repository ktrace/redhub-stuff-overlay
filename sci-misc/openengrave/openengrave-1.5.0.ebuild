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

# libdxfrw is shipped bundled (upstream vendored it as a submodule from a
# sourcecraft mirror, d68fb1ed); Gentoo rebuilds it from the codelibs GitHub
# snapshot pinned to bf80b746. Poured into third_party/libdxfrw by src_prepare
# so cmake/libdxfrw.cmake takes its bundled-source path (FetchContent is
# then never triggered).
LIBDXFRW_COMMIT="bf80b746ab8d839dbb40e469108430023c0ff0e3"
SRC_URI+=" https://github.com/codelibs/libdxfrw/archive/${LIBDXFRW_COMMIT}.tar.gz -> libdxfrw-${LIBDXFRW_COMMIT}.tar.gz"

# Catch2 v3 (tests, BSL-1.0): bundled from the GitHub tag v3.8.1 snapshot
# instead of tests/CMakeLists.txt's FetchContent mirror
# (git.sourcecraft.dev) so src_test stays offline; copied into
# third_party/catch2 by src_prepare (openengrave-1.5.0-catch2-bundled patch).
CATCH2_COMMIT="2b60af89e23d28eefc081bc930831ee9d45ea58b"
SRC_URI+=" https://github.com/catchorg/Catch2/archive/refs/tags/v3.8.1.tar.gz -> catch2-v3.8.1.tar.gz"

LICENSE="Apache-2.0 GPL-3+ Boost-1.0 BSL-1.0"
SLOT="0"
KEYWORDS="~amd64"

IUSE="test"
RESTRICT="!test? ( test )"

BDEPEND="
>=dev-build/cmake-3.24
dev-build/ninja
dev-qt/qttools:6[linguist]
sci-mathematics/clipper2:0/2
"

RDEPEND="
dev-qt/qtbase:6[gui,network,widgets]
dev-qt/qtsvg:6
dev-qt/qtserialport:6
sci-mathematics/clipper2:0/2
"

PATCHES=(
"${FILESDIR}"/openengrave-1.5.0-system-clipper2.patch
"${FILESDIR}"/openengrave-1.5.0-libdxfrw-codelibs-api.patch
"${FILESDIR}"/openengrave-1.5.0-catch2-bundled.patch
)

DOCS=( README.md PLAN.md LICENSE THIRD-PARTY-NOTICES.md CONTRIBUTING.md )

src_prepare() {
cmake_src_prepare

# Replace the upstream (sourcecraft-mirror, d68fb1ed) third_party/libdxfrw
# submodule contents with the codelibs snapshot (bf80b746) from SRC_URI.
# cmake/libdxfrw.cmake builds it as the bundled DXF lib once
# third_party/libdxfrw/src/libdxfrw.h exists (FetchContent path is not taken).
rm -rf "${S}/third_party/libdxfrw" || die "Failed to drop upstream libdxfrw submodule"
cp -a "${WORKDIR}/libdxfrw-${LIBDXFRW_COMMIT}" "${S}/third_party/libdxfrw" \
|| die "Failed to install bundled codelibs/libdxfrw source"

# Catch2 v3.8.1 snapshot -> third_party/catch2 (tests/CMakeLists.txt, patched,
# uses add_subdirectory when OE_BUNDLED_CATCH2=ON; no configure-time fetch).
mkdir -p "${S}/third_party/catch2" || die
cp -a "${WORKDIR}/Catch2-3.8.1/"* "${S}/third_party/catch2/" \
|| die "Failed to install bundled catch2 v3.8.1 source"
}

src_configure() {
# Upstream defaults: GUI on (libs/ui, app, oe-dxf-convert), tests and the
# hardware-stand runner off. The release preset mirrors this.
#
# Gentoo: use the system sci-mathematics/clipper2:0/2 instead of the bundled
# submodule/FetchContent; cmake/clipper2.cmake (system-clipper2 patch) uses
# find_path/find_library + an IMPORTED Clipper2 target instead of add_subdirectory.
# Catch2 is bundled (OE_BUNDLED_CATCH2=ON) so the test phase is offline.
local mycmakeargs=(
-DOE_BUILD_GUI=ON
-DOE_ENABLE_TESTS=$(usex test ON OFF)
-DOE_BUILD_STAND_RUNNER=OFF
-DOE_SYSTEM_CLIPPER2=ON
-DOE_BUNDLED_CATCH2=ON
)
cmake_src_configure
}

src_test() {
cmake_src_test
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
