#include "Rarr.h"
#include <zlib.h>
#ifdef HAVE_LIBDEFLATE
  #include <libdeflate.h>
#endif

#ifndef _COMPRESSION_H
  #define _COMPRESSION_H
  #if defined(RARR_BUNDLED_BLOSC)
    #include "compression_tools/blosc/lib/blosc-1.21.6/blosc.h"
    #include "compression_tools/blosc/lib/lz4-1.10.0/lz4.h"
    #include "compression_tools/blosc/lib/lz4-1.10.0/lz4hc.h"
  #else
    #include <blosc.h>
    #include <lz4.h>
    #include <lz4hc.h>
  #endif
  #if defined(RARR_BUNDLED_ZSTD)
    #include "compression_tools/zstd-1.5.7/zstd.h"
  #else
    #include <zstd.h>
  #endif
#endif

SEXP compress_chunk_BLOSC(
  SEXP input,
  SEXP type_size,
  SEXP cname,
  SEXP clevel,
  SEXP shuffle,
  SEXP blocksize
);
SEXP compress_chunk_LZ4(SEXP input);
SEXP compress_chunk_ZSTD(SEXP input, SEXP compression_level);
SEXP compress_chunk_GZIP(SEXP input, SEXP level);
