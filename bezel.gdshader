// Ported from the author's game in development.
shader_type canvas_item;

// TurnTV: sample the rendered Stage2 image, including CRT optical effects.
uniform sampler2D source_texture : hint_screen_texture, filter_linear, repeat_disable;
// assets/bezel.pngそのもの。ゲーム画面が嵌まる穴を含む筺体ベゼル画像です。
uniform sampler2D bezel_texture : filter_linear, repeat_disable;
// window UVでのゲーム画面矩形（x, y, width, height）。GDScriptが実際の表示矩形から更新します。
uniform vec4 screen_rect = vec4(0.15, 0.02, 0.70, 0.95);
// ピクセル単位のパラメータをUVへ換算するため、GDScriptが実ウィンドウサイズを渡します。
uniform vec2 window_size = vec2(1280.0, 720.0);
uniform float reflection_amount : hint_range(0.0, 1.0) = 0.34;
// 画面とベゼルの境界幅です。2px程度を標準にし、映り込みが画面へにじみません。
uniform float screen_edge_width_px : hint_range(0.0, 16.0) = 2.0;
// この輝度未満の映像は反射へ出さず、暗部がベゼルへにじまないようにします。
uniform float reflection_min_luma : hint_range(0.0, 1.0) = 0.18;
// 反射テクスチャへ掛ける固定25タップGaussianぼかしの半径です。0でぼかしなしになります。
uniform float reflection_blur_px : hint_range(0.0, 16.0) = 1.5;
// 映り込みの外周減光を距離換算する基準幅[px]です。
uniform float carbon_distance_px : hint_range(0.0, 160.0) = 12.0;
// 0なら反射を一定に保ち、1なら外周で黒へ落とします。
uniform float reflection_outer_darkening : hint_range(0.0, 1.0) = 0.78;
// 映り込みの彩度を落とす量です。スローモーション中だけ0より大きくなります。
uniform float reflection_saturation_drop : hint_range(0.0, 1.0) = 0.0;

// assets/bezel.png（1148x860）を実測したゲーム画面用の穴のUV矩形（x, y, width, height）です。
// 画像を差し替えた場合はこの定数を実測し直してください。
const vec4 BEZEL_HOLE_UV = vec4(0.053136, 0.052326, 0.891986, 0.893023);
// bezel.pngの最外周にある、やや明るい縁（画像そのものの意匠）を除いた内側のUV矩形です。
// 縁の輝度差はわずか（実測で外周43〜55/255、本体28〜43/255）でフィルタの影響を受けやすいため、
// 色ではなく実測した縁の厚み（上下約16〜18px、左右約10〜14px、1148x860中）で幾何学的に切ります。
// 画像を差し替えた場合はこの定数も実測し直してください。
const vec4 BEZEL_BLACK_ZONE_UV = vec4(0.012195, 0.020930, 0.975610, 0.958140);

float arcade_rounded_box_sdf(vec2 point, vec2 half_size, float radius) {
    vec2 delta = abs(point) - half_size + vec2(radius);
    return length(max(delta, vec2(0.0))) - radius + min(max(delta.x, delta.y), 0.0);
}

// bezel.png全体（UV 0〜1）を、outer_from〜outer_toの帯（変更前と同じcarbon_distance_px幅の外周）へ収め、
// 画像の穴（hole_from〜hole_to）をscreen_from〜screen_toへ対応づける区分線形変換です。
// window全体ではなく、この外周帯だけへストレッチするため、ウィンドウ全面に広がりません。
float arcade_bezel_axis_remap(float value, float outer_from, float outer_to, float screen_from, float screen_to, float hole_from, float hole_to) {
    if (value <= screen_from) {
        float span = max(screen_from - outer_from, 0.0001);
        return mix(0.0, hole_from, clamp((value - outer_from) / span, 0.0, 1.0));
    }
    if (value >= screen_to) {
        float span = max(outer_to - screen_to, 0.0001);
        return mix(hole_to, 1.0, clamp((value - screen_to) / span, 0.0, 1.0));
    }
    return hole_from + ((value - screen_from) / max(screen_to - screen_from, 0.0001)) * (hole_to - hole_from);
}

vec2 arcade_bezel_uv(vec2 uv, vec2 outer_from, vec2 outer_to) {
    return vec2(
        arcade_bezel_axis_remap(uv.x, outer_from.x, outer_to.x, screen_rect.x, screen_rect.x + screen_rect.z, BEZEL_HOLE_UV.x, BEZEL_HOLE_UV.x + BEZEL_HOLE_UV.z),
        arcade_bezel_axis_remap(uv.y, outer_from.y, outer_to.y, screen_rect.y, screen_rect.y + screen_rect.w, BEZEL_HOLE_UV.y, BEZEL_HOLE_UV.y + BEZEL_HOLE_UV.w));
}

vec2 arcade_source_uv(vec2 local_uv) {
    return screen_rect.xy + local_uv * screen_rect.zw;
}

// 画面外へ出た軸ごとに反転します。実際に反射を描くのは上下・左右の帯だけで、
// 縦横とも画面外となる角領域はfragment側で黒いカーボンだけにします。
vec2 arcade_reflection_local_uv(vec2 local_uv) {
    vec2 reflected_uv = local_uv;
    if (local_uv.x < 0.0) {
        reflected_uv.x = -local_uv.x;
    } else if (local_uv.x > 1.0) {
        reflected_uv.x = 2.0 - local_uv.x;
    }
    if (local_uv.y < 0.0) {
        reflected_uv.y = -local_uv.y;
    } else if (local_uv.y > 1.0) {
        reflected_uv.y = 2.0 - local_uv.y;
    }
    return clamp(reflected_uv, vec2(0.0), vec2(1.0));
}

vec3 arcade_blurred_source(vec2 source_uv) {
    if (reflection_blur_px <= 0.001) {
        return texture(source_texture, source_uv).rgb;
    }
    vec2 texel = vec2(1.0) / vec2(textureSize(source_texture, 0));
    // 5×5固定ループで中間距離も積算し、中央1点が強く残る粗い9点近似を避けます。
    // -2〜2を半径の半分刻みで使うため、最大偏移はreflection_blur_pxに一致します。
    vec2 blur_step = texel * reflection_blur_px * 0.5;
    vec3 color_sum = vec3(0.0);
    float weight_sum = 0.0;
    for (int y = -2; y <= 2; y++) {
        for (int x = -2; x <= 2; x++) {
            vec2 offset = vec2(float(x), float(y));
            // sigma=1.3の2次元Gaussian。中央だけが突出しないため輪郭を確実に崩します。
            float weight = exp(-dot(offset, offset) / 3.38);
            color_sum += texture(source_texture, clamp(source_uv + offset * blur_step,
                screen_rect.xy + texel * 0.5, screen_rect.xy + screen_rect.zw - texel * 0.5)).rgb * weight;
            weight_sum += weight;
        }
    }
    return color_sum / max(weight_sum, 0.0001);
}

void fragment() {
    vec2 screen_size = max(screen_rect.zw, vec2(0.001));
    vec2 local_uv = (UV - screen_rect.xy) / screen_size;

    // 外形は変更前と同じく、画面周囲にcarbon_distance_px分だけ広げた角丸矩形が上限です。
    // bezel.pngはウィンドウ全面ではなく、この帯だけへストレッチします。
    vec2 outer_padding_uv = vec2((carbon_distance_px + 4.0) / window_size.x, (carbon_distance_px + 4.0) / window_size.y);
    vec2 outer_from = screen_rect.xy - outer_padding_uv;
    vec2 outer_to = screen_rect.xy + screen_size + outer_padding_uv;
    vec2 outer_center = (outer_from + outer_to) * 0.5;
    vec2 outer_half_size = (outer_to - outer_from) * 0.5;
    float outer_radius = 14.0 / min(window_size.x, window_size.y);
    float outer_sdf = arcade_rounded_box_sdf(UV - outer_center, outer_half_size, outer_radius);
    float outer_mask = 1.0 - smoothstep(0.0, 1.0 / min(window_size.x, window_size.y), outer_sdf);

    // 画面外へ出た距離をピクセルで扱い、2px程度の境界と外周減光を解像度に依存させません。
    float outside_distance_px = length(max(max(screen_rect.xy - UV, vec2(0.0)), UV - (screen_rect.xy + screen_size)) * window_size);
    float outside_screen = smoothstep(0.0, max(screen_edge_width_px, 0.001), outside_distance_px);
    bool outside_x = local_uv.x < 0.0 || local_uv.x > 1.0;
    bool outside_y = local_uv.y < 0.0 || local_uv.y > 1.0;
    // 右上などの角領域は反射帯に含めず、映像の斜めカットや角の折り返しを発生させません。
    float reflection_strip_mask = 1.0;
    if (outside_x == outside_y) {
        reflection_strip_mask = 0.0;
    }

    // bezel.png全体をouter_from〜outer_toの帯へストレッチし、画像の穴をscreen_rectへ合わせてサンプルします。
    // 穴の内側はどうせ実ゲーム画面がこのColorRectの手前に描かれるため、色・アルファとも無視して構いません。
    vec2 bezel_uv = arcade_bezel_uv(UV, outer_from, outer_to);
    vec4 bezel_sample = texture(bezel_texture, bezel_uv);
    float bezel_mask = bezel_sample.a * outer_mask * outside_screen;

    // bezel.png最外周のやや明るい縁（BEZEL_BLACK_ZONE_UVの外側）には映り込みを届かせません。
    // 色ではなく画像内の位置そのもので判定するため、フィルタやミップの影響を受けません。
    // ベゼル本体の色・アルファ自体は変えず、映り込みの合成量だけをこのマスクで絞ります。
    vec2 black_zone_min = BEZEL_BLACK_ZONE_UV.xy;
    vec2 black_zone_max = BEZEL_BLACK_ZONE_UV.xy + BEZEL_BLACK_ZONE_UV.zw;
    vec2 black_zone_inside = step(black_zone_min, bezel_uv) * step(bezel_uv, black_zone_max);
    float bezel_black_zone_mask = black_zone_inside.x * black_zone_inside.y;

    vec3 reflection = vec3(0.0);
    // 反射のない管面・角・外縁では25タップ処理を省きます。
    if (bezel_mask > 0.0 && reflection_strip_mask > 0.0 && bezel_black_zone_mask > 0.0 && reflection_amount > 0.0) {
        vec2 reflected_uv = arcade_reflection_local_uv(local_uv);
        reflection = arcade_blurred_source(arcade_source_uv(reflected_uv));
        float reflection_luma = dot(reflection, vec3(0.299, 0.587, 0.114));
        float bright_reflection = smoothstep(reflection_min_luma, reflection_min_luma + 0.08, reflection_luma);
        float outer_progress = clamp(outside_distance_px / max(carbon_distance_px, 0.001), 0.0, 1.0);
        float reflection_fade = 1.0 - reflection_outer_darkening * smoothstep(0.0, 1.0, outer_progress);
        reflection *= vec3(0.78, 0.82, 0.88) * reflection_amount * bright_reflection * reflection_fade * reflection_strip_mask * bezel_black_zone_mask;
        reflection = mix(reflection, vec3(dot(reflection, vec3(0.299, 0.587, 0.114))), reflection_saturation_drop);
    }

    // bezel.pngの上に映り込みを重ねます。bezel_maskが0の穴の内側では何も描きません。
    COLOR = vec4(bezel_sample.rgb + reflection * bezel_mask, bezel_mask);
}
