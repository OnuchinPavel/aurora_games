shader_type canvas_item;

uniform float outline_width: hint_range(0.0, 100.0) = 4.0;
uniform vec4 outline_color: source_color = vec4(1.0, 1.0, 0.0, 1.0);
uniform bool show_outline = true;
uniform float pulse_speed: hint_range(0.1, 5.0) = 2.0;
uniform float gradient_power: hint_range(0.1, 3.0) = 1.0;
uniform float smoothness: hint_range(0.1, 2.0) = 0.5; // Новый параметр для сглаживания

// Внутреннее свечение
uniform vec4 inner_glow_color: source_color = vec4(1.0, 1.0, 0.0, 0.3);
uniform bool show_inner_glow = true;

void fragment() {
    vec4 sprite_color = texture(TEXTURE, UV);
    vec4 final_color = sprite_color;

    vec2 pixel_size = TEXTURE_PIXEL_SIZE;
    float pulse = (sin(TIME * pulse_speed) + 1.0) * 0.5;

    // ВНЕШНЕЕ СВЕЧЕНИЕ с улучшенным сглаживанием
    if (show_outline && sprite_color.a == 0.0 && outline_width > 0.0) {
        float distance_field = outline_width + 1.0;

        // Более детальная проверка с субпиксельной точностью
        for (float radius = 0.5; radius <= outline_width; radius += 0.5) {
            float sample_alpha = 0.0;
            float samples = 16.0; // Больше сэмплов для плавности

            for (float i = 0.0; i < samples; i += 1.0) {
                float angle = i * 6.28318 / samples;
                vec2 offset = vec2(cos(angle), sin(angle)) * pixel_size * radius;
                sample_alpha += texture(TEXTURE, UV + offset).a;
            }

            sample_alpha /= samples;

            if (sample_alpha > 0.0) {
                // Интерполяция для плавного перехода
                float prev_radius = max(0.5, radius - 0.5);
                distance_field = mix(prev_radius, radius, sample_alpha);
                break;
            }
        }

        if (distance_field <= outline_width) {
            // Сглаженный градиент с smoothstep
            float normalized_distance = distance_field / outline_width;
            float gradient_strength = 1.0 - pow(normalized_distance, gradient_power);
            gradient_strength = smoothstep(0.0, 1.0, gradient_strength);

            float animated_alpha = 0.3 + pulse * 0.7;

            vec4 gradient_outline = outline_color;
            gradient_outline.a *= gradient_strength * animated_alpha;

            final_color = gradient_outline;
        }
    }

    // ВНУТРЕННЕЕ СВЕЧЕНИЕ с улучшенным сглаживанием
    if (show_inner_glow && sprite_color.a > 0.0) {
        float edge_distance = 0.0;
        float samples = 8.0;

        // Проверяем расстояние до края более точно
        for (float radius = 0.5; radius <= 2.0; radius += 0.5) {
            float transparency_found = 0.0;

            for (float i = 0.0; i < samples; i += 1.0) {
                float angle = i * 6.28318 / samples;
                vec2 offset = vec2(cos(angle), sin(angle)) * pixel_size * radius;
                float alpha = texture(TEXTURE, UV + offset).a;

                if (alpha == 0.0) {
                    transparency_found += 1.0;
                }
            }

            transparency_found /= samples;

            if (transparency_found > 0.0) {
                edge_distance = radius;
                break;
            }
        }

        if (edge_distance > 0.0 && edge_distance <= 2.0) {
            // Плавный переход для внутреннего свечения
            float inner_intensity = 1.0 - smoothstep(0.0, 2.0, edge_distance);
            float inner_pulse = 0.3 + pulse * 0.4;

            final_color.rgb = mix(sprite_color.rgb, inner_glow_color.rgb,
                                inner_glow_color.a * inner_intensity * inner_pulse);
        }
    }

    COLOR = final_color;
}