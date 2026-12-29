// Not upstream's file: BeatRealms 3D's own curve behind the same interface (see UPSTREAM.txt).
#include "Effekseer.SplineGenerator.h"

#include <algorithm>

namespace Effekseer
{

void SplineGenerator::AddVertex(const SIMD::Vec3f& v)
{
	points_.push_back(v);
}

void SplineGenerator::Calculate()
{
	const size_t count = points_.size();
	slopes_.resize(count);
	for (size_t i = 0; i < count; i++)
	{
		const size_t before = i > 0 ? i - 1 : 0;
		const size_t after = std::min(i + 1, count - 1);
		slopes_[i] = (points_[after] - points_[before]) * 0.5f;
	}
}

void SplineGenerator::Reset()
{
	points_.clear();
	slopes_.clear();
}

SIMD::Vec3f SplineGenerator::GetValue(float t) const
{
	if (points_.empty())
		return SIMD::Vec3f(0.0f, 0.0f, 0.0f);

	const float last = static_cast<float>(points_.size() - 1);
	const float at = std::min(std::max(t, 0.0f), last);
	const size_t i = static_cast<size_t>(at);
	if (i + 1 >= points_.size() || slopes_.size() != points_.size())
		return points_[i];

	const float x = at - static_cast<float>(i);
	const float rise = x * x * (3.0f - 2.0f * x);
	const float leave = x * (1.0f - x) * (1.0f - x);
	const float arrive = x * x * (x - 1.0f);
	return points_[i] * (1.0f - rise) + points_[i + 1] * rise + slopes_[i] * leave + slopes_[i + 1] * arrive;
}

} // namespace Effekseer
