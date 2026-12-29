#pragma once
// Stands in for Jolt's header of this name (the include path puts this folder first). Jolt's own says that it is
// "taken and adapted from Numerical Recipes", whose code may not ship in a paid app without a licence of its own.
// This one is written from the mathematics: Jacobi's method turns the matrix in one coordinate plane after another,
// each time by the angle that makes that plane's off-diagonal entry zero, until only the diagonal is left.
//
// Same contract as Jolt's: outEigVec comes in as the identity and leaves with one unit eigenvector a column,
// outEigVal[i] belonging to column i. False when it does not settle.
#include <cmath>

JPH_NAMESPACE_BEGIN

template <class Vector, class Matrix>
bool EigenValueSymmetric(const Matrix& inMatrix, Matrix& outEigVec, Vector& outEigVal) {
    constexpr int kSweeps = 24;
    const uint n = inMatrix.GetRows();
    Matrix a = inMatrix;
    // Two columns, then two rows, mixed by one plane rotation.
    const auto turnColumns = [n](Matrix& m, uint p, uint q, float c, float s) {
        for (uint r = 0; r < n; ++r) {
            const float x = m(r, p), y = m(r, q);
            m(r, p) = c * x - s * y;
            m(r, q) = s * x + c * y;
        }
    };
    const auto turnRows = [n](Matrix& m, uint p, uint q, float c, float s) {
        for (uint r = 0; r < n; ++r) {
            const float x = m(p, r), y = m(q, r);
            m(p, r) = c * x - s * y;
            m(q, r) = s * x + c * y;
        }
    };
    for (int sweep = 0; sweep < kSweeps; ++sweep) {
        float off = 0.0f, on = 0.0f;
        for (uint r = 0; r < n; ++r) {
            on += a(r, r) * a(r, r);
            for (uint c = r + 1; c < n; ++c) off += a(r, c) * a(r, c);
        }
        if (!(off > on * 1.0e-14f)) {
            for (uint i = 0; i < n; ++i) outEigVal[i] = a(i, i);
            return std::isfinite(on);
        }
        for (uint p = 0; p < n; ++p) {
            for (uint q = p + 1; q < n; ++q) {
                if (a(p, q) == 0.0f) continue;
                // The rotated entry is cos(2t) a_pq + sin(2t) (a_pp - a_qq) / 2; this t makes it zero.
                const float t = 0.5f * std::atan2(2.0f * a(p, q), a(q, q) - a(p, p));
                const float c = std::cos(t), s = std::sin(t);
                turnColumns(a, p, q, c, s);
                turnRows(a, p, q, c, s);
                turnColumns(outEigVec, p, q, c, s);
            }
        }
    }
    return false;
}

JPH_NAMESPACE_END
