#ifndef __EFFEKSEER_PERLIN_NOISE_H__
#define __EFFEKSEER_PERLIN_NOISE_H__

// Not upstream's file: BeatRealms 3D's own gradient noise behind the same interface (see UPSTREAM.txt).

#include <cmath>
#include <cstddef>
#include <cstdint>

#include "../SIMD/Bridge.h"
#include "../SIMD/Vec3f.h"

namespace Effekseer
{

class PerlinNoise
{
	uint32_t seed_ = 0;

	static uint32_t Mix(uint32_t h) noexcept
	{
		h = (h ^ (h >> 15)) * 2654435769u;
		h = (h ^ (h >> 13)) * 1540483477u;
		return h ^ (h >> 15);
	}

	// What the lattice point at adds at an offset from it: a slope of its own along each axis.
	float Corner(const int32_t* at, const float* offset) const noexcept
	{
		uint32_t h = Mix(seed_ + static_cast<uint32_t>(at[0]));
		h = Mix(h + static_cast<uint32_t>(at[1]));
		h = Mix(h + static_cast<uint32_t>(at[2]));
		float sum = 0.0f;
		for (int axis = 0; axis < 3; axis++)
		{
			const float slope = static_cast<float>((h >> (10 * axis)) & 1023u) / 511.5f - 1.0f;
			sum += slope * offset[axis];
		}
		return sum;
	}

public:
	PerlinNoise() = default;

	explicit PerlinNoise(uint32_t seed)
	{
		setSeed(seed);
	}

	void setSeed(uint32_t seed)
	{
		seed_ = Mix(seed + 0x9e37u);
	}

	// Smooth noise about zero.
	float SetNoise(const SIMD::Vec3f& position) const noexcept
	{
		const float p[3] = {position.GetX(), position.GetY(), position.GetZ()};
		int32_t cell[3];
		float inside[3];
		float ease[3];
		for (int axis = 0; axis < 3; axis++)
		{
			const float low = std::floor(p[axis]);
			cell[axis] = static_cast<int32_t>(low);
			inside[axis] = p[axis] - low;
			const float t = inside[axis];
			ease[axis] = t * t * t * (10.0f + t * (6.0f * t - 15.0f));
		}

		float sum = 0.0f;
		for (int corner = 0; corner < 8; corner++)
		{
			int32_t at[3];
			float offset[3];
			float weight = 1.0f;
			for (int axis = 0; axis < 3; axis++)
			{
				const int up = (corner >> axis) & 1;
				at[axis] = cell[axis] + up;
				offset[axis] = inside[axis] - static_cast<float>(up);
				weight *= up ? ease[axis] : 1.0f - ease[axis];
			}
			sum += weight * Corner(at, offset);
		}
		return sum;
	}

	float Noise(const SIMD::Vec3f& position) const noexcept
	{
		return 0.5f + 0.5f * SetNoise(position);
	}

	// Octaves, each twice as fine and half as strong, about one half.
	float OctaveNoise(std::size_t octaves, const SIMD::Vec3f& position) const noexcept
	{
		float sum = 0.0f;
		float scale = 1.0f;
		for (std::size_t i = 0; i < octaves; i++)
		{
			sum += SetNoise(position * scale) / scale;
			scale *= 2.0f;
		}
		return 0.5f + 0.5f * sum;
	}
};

} // namespace Effekseer

#endif
