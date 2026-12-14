#include "utils.h"

// Returns TRUE if every element of `x` equals the scalar `fill`. If `fill` is
// NA (or NaN), returns TRUE if every element of `x` is NA/NaN. Exits at the
// first mismatch.
SEXP is_all_fill(SEXP x, SEXP _fill) {
  R_xlen_t n = Rf_xlength(x);
  bool result = true;
  
  // It can (rarely) happen that fill and x have different types. In particular,
  // large integers are stored as doubles in R.
  SEXP fill = coerceVector(_fill, TYPEOF(x));

  switch (TYPEOF(x)) {
  case LGLSXP: {
    const int *px = LOGICAL(x);
    int f = LOGICAL(fill)[0];
    for (R_xlen_t i = 0; i < n; i++) {
      if (px[i] != f) {
        result = false;
        break;
      }
    }
    break;
  }
  case INTSXP: {
    const int *px = INTEGER(x);
    int f = INTEGER(fill)[0];
    for (R_xlen_t i = 0; i < n; i++) {
      if (px[i] != f) {
        result = false;
        break;
      }
    }
    break;
  }
  case REALSXP: {
    const double *px = REAL(x);
    double f = REAL(fill)[0];
    if (ISNAN(f)) {
      for (R_xlen_t i = 0; i < n; i++) {
        if (!ISNAN(px[i])) {
          result = false;
          break;
        }
      }
    } else {
      // NaN compares false, so NA elements correctly return FALSE
      for (R_xlen_t i = 0; i < n; i++) {
        if (!(px[i] == f)) {
          result = false;
          break;
        }
      }
    }
    break;
  }
  case STRSXP: {
    SEXP f = STRING_ELT(fill, 0);
    for (R_xlen_t i = 0; i < n; i++) {
      SEXP el = STRING_ELT(x, i);
      if (el != f &&
          (el == NA_STRING || f == NA_STRING ||
           strcmp(translateCharUTF8(el), translateCharUTF8(f)) != 0)) {
        result = false;
        break;
      }
    }
    break;
  }
  default:
    error("unsupported type for `x`: %s", type2char(TYPEOF(x)));
  }

  return ScalarLogical(result);
}
