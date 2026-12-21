# Copyright 2026 Gentoo Authors
# Distributed under the terms of the GNU General Public License v2

EAPI=8

RPM_COMPRESS_TYPE="zstd"

inherit desktop edo optfeature rpm xdg

MY_P="atelierb-free-${PV}"
QT_PV="6.11.3"
QT_P="${QT_PV}-0-202610220312"
QT_ARCH="Linux-RHEL_9_6-GCC-Linux-RHEL_9_6-X86_64"
QT_URI="https://download.qt.io/online/qtsdkrepository/linux_x64/desktop/qt6_${QT_PV//.}/qt6_${QT_PV//.}/qt.qt6.${QT_PV//.}.linux_gcc_64"

DESCRIPTION="IDE for formal modelling and verification with the B method"
HOMEPAGE="https://www.atelierb.eu/"
# The vendor binaries cannot use the Qt and ICU from ::gentoo, so both are
# bundled:
# - They hold copy relocations against Qt, which crash with ::gentoo's Qt 6
#   as it is built with -mno-direct-extern-access (protected symbols).
#   Use the official Qt build of the version the vendor built against;
#   unlike distribution packages it is relocatable. It comes with its own
#   ICU 73.
# - They need ICU's versioned symbols (ucnv_open_77), which ::gentoo's ICU
#   lacks as it is built with --disable-renaming. Take the ICU of the Fedora
#   release the vendor package targets, from Koji as it keeps the packages
#   past the Fedora EOL. On bumps, prefer a vendor package whose ICU major
#   version differs from ::gentoo's: two incompatible builds with one soname
#   cannot coexist in a process (hence not fedora-45, ICU 78).
SRC_URI="
	https://www.atelierb.eu/wp-content/uploads/2026/12/${MY_P}-fedora-44.rpm
	https://kojipkgs.fedoraproject.org/packages/icu/77.1/4.fc44/x86_64/libicu-77.1-4.fc44.x86_64.rpm
	${QT_URI}/${QT_P}icu-linux-Rhel8.6-x86_64.7z
	${QT_URI}/${QT_P}qtbase-${QT_ARCH}.7z
	${QT_URI}/${QT_P}qtsvg-${QT_ARCH}.7z
"
S="${WORKDIR}"

# BSD: ICU, GPL/LGPL-3: Qt
LICENSE="Atelier-B-Community BSD || ( GPL-2 GPL-3 LGPL-3 )"
SLOT="0"
KEYWORDS="-* ~amd64"
RESTRICT="bindist mirror strip"

# The bundled QtNetwork links libgssapi_krb5.so.2, which heimdal lacks.
RDEPEND="
	app-arch/brotli:0/1
	app-arch/zstd
	app-crypt/mit-krb5
	dev-libs/glib:2
	dev-libs/gmp:=
	media-libs/fontconfig
	media-libs/freetype
	media-libs/libglvnd[X]
	sys-apps/dbus
	virtual/zlib
	x11-libs/libX11
	x11-libs/libxcb
	x11-libs/libxkbcommon[X]
	x11-libs/xcb-util
	x11-libs/xcb-util-cursor
	x11-libs/xcb-util-image
	x11-libs/xcb-util-keysyms
	x11-libs/xcb-util-renderutil
	x11-libs/xcb-util-wm
"
BDEPEND="app-arch/7zip"

QA_PREBUILT="*"

src_unpack() {
	mkdir "${S}/qt" || die

	local a
	for a in ${A}; do
		case ${a} in
			*.rpm) rpm_unpack ${a} ;;
			# Skip the development symlinks: 7zip deems some of them dangerous
			# and fails, which rules out unpacker.eclass.
			*.7z) edo 7z x -y -bd -o"${S}/qt" '-x!lib/*.so' "${DISTDIR}/${a}" ;;
		esac
	done
}

src_install() {
	local abdir="/opt/${MY_P}"

	newicon -s 128 "${S}/opt/${MY_P}/share/icons/AtelierB128.png" ${PN}.png
	make_desktop_entry ${PN} "Atelier B" ${PN} "Development;IDE"

	# Move rather than copy to avoid duplicating the large vendor tree
	# in the build directory.
	dodir /opt
	mv "${S}/opt/${MY_P}" "${ED}/opt/" || die
	# Empty in the vendor package; bbatch refuses to start without it.
	keepdir "${abdir}/press/bdb"

	# Everything is found through the RUNPATHs of the vendor binaries and of
	# Qt, which point to lib. Do not set LD_LIBRARY_PATH instead: it would
	# leak into the programs Atelier B starts, such as a Qt 6 PDF viewer.
	dosym lib64 "${abdir}/lib"
	cp -pP \
		"${S}"/qt/lib/libQt6{Concurrent,Core,DBus,Gui,Network,PrintSupport,Svg,SvgWidgets,Widgets,XcbQpa,Xml}.so.6* \
		"${S}"/qt/libicu{data,i18n,uc}.so.73* \
		"${S}"/usr/lib64/libicu{data,i18n,uc}.so.77* \
		"${ED}${abdir}/lib64/" || die

	local plugin
	for plugin in iconengines/libqsvgicon imageformats/libq{gif,ico,jpeg,svg} \
		platforminputcontexts/lib{compose,ibus}platforminputcontextplugin \
		platforms/libqxcb printsupport/libcupsprintersupport \
		xcbglintegrations/libqxcb-{egl,glx}-integration
	do
		dodir "${abdir}/plugins/${plugin%/*}"
		cp -p "${S}/qt/plugins/${plugin}.so" \
			"${ED}${abdir}/plugins/${plugin%/*}/" || die
	done
	cat > "${ED}${abdir}/bin/qt.conf" <<-EOF || die
		[Paths]
		Prefix = ..
	EOF

	dosym -r "${abdir}/bin/AtelierB" /usr/bin/${PN}
}

pkg_postinst() {
	xdg_pkg_postinst
	optfeature "printing support" net-print/cups
}
