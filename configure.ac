dnl Process this file with autoconf to produce a configure script.
dnl author: Mike Smith (grimbough@gmail.com)

AC_PREREQ([2.65])
AC_INIT([Rarr], [0.0.0.9000], [grimbough@gmail.com])
AC_CONFIG_SRCDIR([src])
AC_PROG_CC

m4_include([tools/ax_gcc_x86_cpu_supports.m4])
m4_include([tools/ax_check_compile_flag.m4])

: ${R_HOME=`R RHOME`}
if test -z "${R_HOME}"; then
  echo "could not determine R_HOME"
  exit 1
fi

AC_SUBST(CC, `"${R_HOME}/bin/R" CMD config CC`)
AC_SUBST(CXX, `"${R_HOME}/bin/R" CMD config CXX`)
AC_SUBST(CFLAGS, `"${R_HOME}/bin/R" CMD config CFLAGS`)
AC_SUBST(CXXFLAGS, `"${R_HOME}/bin/R" CMD config CXXFLAGS`)
AC_SUBST(CPICFLAGS, `"${R_HOME}/bin/R" CMD config CPICFLAGS`)
AC_SUBST(CXXPICFLAGS, `"${R_HOME}/bin/R" CMD config CXXPICFLAGS`)
AC_SUBST(CPPFLAGS, `"${R_HOME}/bin/R" CMD config CPPFLAGS`)
AC_SUBST(MAKE, `"${R_HOME}/bin/R" CMD config MAKE`)
AC_SUBST(RANLIB, `"${R_HOME}/bin/R" CMD config RANLIB`)

dnl seems unreliable as to whether this information is available
AR=`"${R_HOME}/bin/R" CMD config AR`
AS_IF([test "x$AR" = "xERROR: no information for variable 'AR'"], [AC_PATH_PROG([AR], [ar])], [])
AC_SUBST(AR)

R_CPPFLAGS=`"${R_HOME}/bin/R" CMD config --cppflags`

if [[ -z "$R_CPPFLAGS" ]]; then
  R_CPPFLAGS=""
  NO_RLIB="-DNO_RLIB"
else
  NO_RLIB=""
fi

echo "NO_RLIB=${NO_RLIB}"
echo "R_CPPFLAGS=${R_CPPFLAGS}"

AC_SUBST(R_CPPFLAGS)
AC_SUBST(NO_RLIB)

AC_CONFIG_FILES([src/Makevars])

##############################

AC_ARG_WITH(bundled-libraries,,
  [
    bundled_libs="yes"
    AC_MSG_NOTICE([Forcing the use of bundled compression libraries])
  ],
  [
    bundled_libs="no"
  ])

dnl we will use the bundled compression libraries if: requested OR this is the BBS
AS_IF([test "x$bundled_libs" = xyes],
      [AC_MSG_NOTICE(requesting bundled libs)],
      [test "${IS_BIOC_BUILD_MACHINE}" = "true"],
      [AC_MSG_NOTICE(is Bioc build machine)],
      [
        AC_MSG_NOTICE(is NOT Bioc build machine)
        HAVE_ZSTD="yes"
        HAVE_BLOSC="yes"
      ])
      
##############################
# zlib is already required by R itself so this should be safe
AC_MSG_NOTICE(checking for zlib...)
AC_CHECK_HEADERS([zlib.h],, [AC_MSG_ERROR([zlib.h not found: zlib development files are required])])
AC_CHECK_LIB([z], [deflateInit2_],, [AC_MSG_ERROR([libz not found: zlib is required])])

##############################
AC_MSG_NOTICE(checking for libdeflate (optional, faster gzip)...)
HAVE_LIBDEFLATE=no
AC_CHECK_HEADERS([libdeflate.h], [HAVE_LIBDEFLATE_H=yes])
if test "x$HAVE_LIBDEFLATE_H" = "xyes"; then
  AC_CHECK_LIB([deflate], [libdeflate_alloc_compressor], [HAVE_LIBDEFLATE=yes],)
fi
if test "x$HAVE_LIBDEFLATE" = "xyes"; then
  AC_MSG_NOTICE(Using libdeflate for gzip compression)
  AC_SUBST(LIBDEFLATE_CPPFLAGS, -DHAVE_LIBDEFLATE)
  AC_SUBST(LIBDEFLATE_LIB, -ldeflate)
else
  AC_MSG_NOTICE(libdeflate not found, using zlib for gzip compression)
  AC_SUBST(LIBDEFLATE_CPPFLAGS, "")
  AC_SUBST(LIBDEFLATE_LIB, "")
fi

##############################
AC_MSG_NOTICE(configuring the Zstd filter...)

if test "x$HAVE_ZSTD" = "xyes"; then
  AC_CHECK_HEADERS([zstd.h], [HAVE_ZSTD_H="yes"], [unset HAVE_ZSTD])
  if test "x$HAVE_ZSTD_H" = "xyes"; then
    AC_CHECK_LIB([zstd], [ZSTD_decompress],, [unset HAVE_ZSTD])
  fi
fi

if test -z "$HAVE_ZSTD"; then
  AC_MSG_NOTICE(compiling bundled Zstd library)
  AC_SUBST(BUILD_ZSTD, libzstd.a)
  AC_SUBST(ZSTD_LIB, ./compression_tools/zstd-1.5.7/libzstd.a)
  dnl blosc needs to find the bundled zstd headers when they are what we build against
  ZSTD_INCLUDE="-I../../../zstd-1.5.7"
  dnl tells the package headers to include the bundled copy rather than <zstd.h>
  ZSTD_CPPFLAGS="-DRARR_BUNDLED_ZSTD"
else
  AC_MSG_NOTICE(Using system Zstd library)
  AC_SUBST(BUILD_ZSTD, "")
  AC_SUBST(ZSTD_LIB, -lzstd)
  ZSTD_INCLUDE=""
  ZSTD_CPPFLAGS=""
fi
AC_SUBST(ZSTD_INCLUDE)
AC_SUBST(ZSTD_CPPFLAGS)

##############################

AC_MSG_NOTICE(configuring the BLOSC filter...)

dnl the code includes and calls lz4 directly, so a system blosc is only usable
dnl together with the system lz4 headers and library
if test "x$HAVE_BLOSC" = "xyes"; then
  AC_CHECK_HEADERS([blosc.h lz4.h lz4hc.h],, [unset HAVE_BLOSC])
  if test "x$HAVE_BLOSC" = "xyes"; then
    AC_CHECK_LIB([blosc], [blosc_compress],, [unset HAVE_BLOSC])
  fi
  if test "x$HAVE_BLOSC" = "xyes"; then
    AC_CHECK_LIB([lz4], [LZ4_compress_default],, [unset HAVE_BLOSC])
  fi
fi

dnl Rarr exposes all the compressors c-blosc supports (blosclz, lz4, lz4hc,
dnl snappy, zlib, zstd) but a system blosc can be built without some of them,
dnl so only use it if it supports all of them.
if test "x$HAVE_BLOSC" = "xyes"; then
  AC_MSG_CHECKING([whether system blosc supports all compressors])
  AC_RUN_IFELSE(
    [AC_LANG_SOURCE([[
#include <stdio.h>
#include <string.h>
#include <blosc.h>
int main(void) {
  const char *want[] = {"blosclz", "lz4", "lz4hc", "snappy", "zlib", "zstd"};
  char list[512], name[32];
  snprintf(list, sizeof(list), ",%s,", blosc_list_compressors());
  for (int i = 0; i < 6; i++) {
    snprintf(name, sizeof(name), ",%s,", want[i]);
    if (strstr(list, name) == NULL) return 1;
  }
  return 0;
}
    ]])],
    [AC_MSG_RESULT([yes])],
    [AC_MSG_RESULT([no]); unset HAVE_BLOSC],
    [AC_MSG_RESULT([cannot check when cross-compiling]); unset HAVE_BLOSC])
fi

dnl if there's not a system install of blosc build our own version

if test -z "$HAVE_BLOSC"; then

  AC_MSG_NOTICE(compiling bundled BLOSC library)

  ## check if we have an x86 CPU
  machine=`uname -m`
  AS_CASE([$machine],
    [*86*], [x86_CPU=true],
    [x86_CPU=false]
  )
  
  ## see if -msse2 is a supported flag
  AX_CHECK_COMPILE_FLAG([-msse2], [MSSE2=true], [MSSE2=false])
  
  IS_BIOC_BUILD_MACHINE=${IS_BIOC_BUILD_MACHINE:-false}
  
  if [ "${IS_BIOC_BUILD_MACHINE}" == true ]; then
    AC_MSG_NOTICE(Bioc build machine; disabling MAVX2)
    MAVX2=false
  else
    ## see if -mavx2 is a supported flag
    AX_CHECK_COMPILE_FLAG([-mavx2], [MAVX2=true], [MAVX2=false])
  fi
  
  # 4th element used during cross-compilation (WASM)
  AC_RUN_IFELSE(
        [AC_LANG_PROGRAM([#include <stdlib.h>],
          [__builtin_cpu_init ();])
        ],
        [ax_cv_gcc_check_x86_cpu_init=true],
        [ax_cv_gcc_check_x86_cpu_init=false],
        [ax_cv_gcc_check_x86_cpu_init=false])
  
  ## check CPU supports sse2 and avx2
  if [ "$x86_CPU" == true ] && [ "$ax_cv_gcc_check_x86_cpu_init" == true ]; then
      AX_GCC_X86_CPU_SUPPORTS(sse2, [SSE2_SUPPORTED=true], [SSE2_SUPPORTED=false])
      if [ "$MAVX2" = true ]; then
        AX_GCC_X86_CPU_SUPPORTS(avx2, [AVX2_SUPPORTED=true], [AVX2_SUPPORTED=false])
      fi
  else
      SSE2_SUPPORTED=false
      AVX2_SUPPORTED=false
  fi
  
  if [ "$MSSE2" = true ] && [ "$SSE2_SUPPORTED" = true ] ; then
    SSE2="-DSHUFFLE_SSE2_ENABLED"
    SSE2_BITSHUFFLE='bitshuffle-sse2.o: bitshuffle-sse2.c
	$(CC) $(FLAGS) -msse2 -c bitshuffle-sse2.c'
    SSE2_BITSHUFFLE_OBJ='bitshuffle-sse2.o'
    SSE2_SHUFFLE='shuffle-sse2.o: shuffle-sse2.c
	$(CC) $(FLAGS) -msse2 -c shuffle-sse2.c'
    SSE2_SHUFFLE_OBJ='shuffle-sse2.o'
    SSE2_OBJ_PATH='lib/blosc-1.21.6/'
  else
    SSE2=""
    SSE2_BITSHUFFLE=""
    SSE2_SHUFFLE=""
    SSE2_BITSHUFFLE_OBJ=""
    SSE2_SHUFFLE_OBJ=""
    SSE2_OBJ_PATH=""
  fi
  
  AC_SUBST(SSE2)
  AC_SUBST(SSE2_BITSHUFFLE)
  AC_SUBST(SSE2_SHUFFLE)
  AC_SUBST(SSE2_BITSHUFFLE_OBJ)
  AC_SUBST(SSE2_SHUFFLE_OBJ)
  AC_SUBST(SSE2_OBJ_PATH)
  
  if [ "$MAVX2" = true ] && [ "$AVX2_SUPPORTED" = true ] ; then
    AVX2="-DSHUFFLE_AVX2_ENABLED"
    AVX2_BITSHUFFLE='bitshuffle-avx2.o: bitshuffle-avx2.c
	$(CC) $(FLAGS) -mavx2 -c bitshuffle-avx2.c'
    AVX2_BITSHUFFLE_OBJ='bitshuffle-avx2.o'
    AVX2_SHUFFLE='shuffle-avx2.o: shuffle-avx2.c
	$(CC) $(FLAGS) -mavx2 -c shuffle-avx2.c'
    AVX2_SHUFFLE_OBJ='shuffle-avx2.o'
    AVX2_OBJ_PATH='lib/blosc-1.21.6/'
  else
    AVX2=""
    AVX2_BITSHUFFLE=""
    AVX2_SHUFFLE=""
    AVX2_BITSHUFFLE_OBJ=""
    AVX2_SHUFFLE_OBJ=""
    AVX2_OBJ_PATH=""
  fi
  
  AC_SUBST(AVX2)
  AC_SUBST(AVX2_BITSHUFFLE)
  AC_SUBST(AVX2_SHUFFLE)
  AC_SUBST(AVX2_BITSHUFFLE_OBJ)
  AC_SUBST(AVX2_SHUFFLE_OBJ)
  AC_SUBST(AVX2_OBJ_PATH)
  
  AC_SUBST(BUILD_BLOSC, "libblosc.a")
  AC_SUBST(BLOSC_INCLUDE, "-I./lib/blosc-1.21.6")
  AC_SUBST(BLOSC_LIB, "./compression_tools/blosc/libblosc.a")
  dnl tells the package headers to include the bundled copies rather than <blosc.h> and <lz4.h>
  BLOSC_CPPFLAGS="-DRARR_BUNDLED_BLOSC"
else
  AC_MSG_NOTICE(Using system BLOSC library)
  AC_SUBST(BUILD_BLOSC, "")
  AC_SUBST(BLOSC_INCLUDE, "")
  AC_SUBST(BLOSC_LIB, "-lblosc -llz4")
  BLOSC_CPPFLAGS=""
fi
AC_SUBST(BLOSC_CPPFLAGS)

AC_CONFIG_FILES([src/compression_tools/blosc/lib/blosc-1.21.6/Makefile src/compression_tools/blosc/Makefile src/compression_tools/blosc/lib/snappy-1.2.2/Makefile])
AC_OUTPUT
