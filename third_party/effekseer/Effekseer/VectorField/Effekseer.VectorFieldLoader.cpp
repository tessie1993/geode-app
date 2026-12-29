// Not upstream's file: vector field files are not read here (see UPSTREAM.txt).
#include "Effekseer.VectorFieldLoader.h"

namespace Effekseer
{

VectorFieldLoader::VectorFieldLoader(::Effekseer::FileInterfaceRef fileInterface)
	: fileInterface_(fileInterface)
{
}

VectorFieldRef VectorFieldLoader::Load(const char16_t*)
{
	return nullptr;
}

VectorFieldRef VectorFieldLoader::Load(const void*, int32_t)
{
	return nullptr;
}

void VectorFieldLoader::Unload(VectorFieldRef)
{
}

} // namespace Effekseer
