#ifndef __EFFEKSEER_SPLINE_GENERATOR_H__
#define __EFFEKSEER_SPLINE_GENERATOR_H__

// Not upstream's file: BeatRealms 3D's own curve behind the same interface (see UPSTREAM.txt).

#include "../SIMD/Vec3f.h"
#include "../Utils/Effekseer.CustomAllocator.h"

namespace Effekseer
{

// A smooth curve through every point: a cubic Hermite whose slope at a point is half the way between its neighbours.
class SplineGenerator
{
	CustomAlignedVector<SIMD::Vec3f> points_;
	CustomAlignedVector<SIMD::Vec3f> slopes_;

public:
	void AddVertex(const SIMD::Vec3f& v);

	void Calculate();

	void Reset();

	SIMD::Vec3f GetValue(float t) const;
};

} // namespace Effekseer

#endif
