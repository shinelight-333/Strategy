shader_type canvas_item;
render_mode unshaded;

uniform sampler2D scene : hint_screen_texture, filter_nearest, repeat_disable;
uniform vec4 sky;
uniform vec2 house;
uniform vec2 portal;
uniform vec2 boundary;
uniform vec2 plot_center;
uniform bool crimson;
uniform bool dome;
varying vec2 world_pos;

void vertex() {
	world_pos = VERTEX;
}

float noise_at(vec2 p) {
	vec2 i = floor(p);
	vec2 t = smoothstep(vec2(0.), vec2(1.), fract(p));
	vec4 k = dot(i, vec2(1.,57.)) + vec4(0.,1.,57.,58.);
	vec4 n = fract(sin(k)*43758.5453);
	return mix(mix(n.x,n.y,t.x), mix(n.z,n.w,t.x), t.y);
}

float pool(vec2 source, vec2 radius) {
	vec2 d = (world_pos-source) / radius;
	return exp(-dot(d,d)*1.6);
}

void fragment() {
	vec3 base = texture(scene, SCREEN_UV).rgb;
	vec2 p = world_pos;
	float border = dot(abs(p-plot_center)/boundary,vec2(1.));
	float edge = smoothstep(.60,1.35,border);
	vec3 dawn = base*vec3(.86,.99,1.06)+vec3(.03,.055,.10);
	vec3 evening = base*vec3(1.12,.72,.56)+vec3(.12,.015,.066);
	evening = mix(evening,evening*vec3(.54,.51,.85),edge*.74);
	vec3 moon = base*vec3(.16,.33,.51)+vec3(.010,.035,.115);
	moon *= 1.-.41*edge;
	vec3 color = dawn*sky.x + base*sky.y + evening*sky.z + moon*sky.w;
	float ray = noise_at(vec2((p.x-.97*p.y)/87.,.2));
	float amber = noise_at(vec2((p.x+1.31*p.y)/113.,2.8));
	float haze = noise_at(vec2(p.x/170.+TIME*.016,p.y/24.));
	color += sky.x*(smoothstep(.59,.87,ray)*vec3(.16,.135,.062) + edge*haze*vec3(.13,.14,.15));
	color += sky.y*smoothstep(.72,.93,ray)*vec3(.066,.06,.02);
	color += sky.z*(smoothstep(.48,.83,amber)*vec3(.235,.115,.008)+vec3(.13,.055,.0)*(1.-edge));
	float glow = sky.w+sky.z*.50;
	color += glow*pool(house+vec2(0.,17.),vec2(194.,98.))*vec3(.71,.34,.058);
	color += glow*pool(portal,vec2(172.,86.))*vec3(.012,.43,.48);
	// Экранная кромка купола охватывает все клетки участка.
	float rim = dome ? length((p-plot_center)/boundary) : border;
	if (crimson && rim>1.) {
		float low = noise_at(vec2(p.x/124.-TIME*.03,p.y/31.+haze*1.35));
		float curl = noise_at(vec2(p.x/64.+TIME*.046,p.y/13.+low*1.6));
		float veil = smoothstep(1.,1.12,rim)*(.24+.54*smoothstep(.13,.94,low)+.20*curl);
		color = mix(color,color*.50+vec3(.54,.022,.122)*(.4+low*.68+curl*.24),veil);
	}
	COLOR = vec4(color,1.);
}
