// The Ghost: the same coat, fresnel alpha (solid edge, see-through middle), no shadows.
shader_type spatial;
render_mode cull_back, diffuse_burley, specular_schlick_ggx, depth_prepass_alpha, shadows_disabled;
#define COAT_ALPHA
#include "res://shaders/cat/cat_coat.gdshaderinc"
