package chimera.ui;

import flixel.tweens.FlxEase;
import flixel.util.FlxColor;
import chimera.backend.ClientPrefs;

/**
 * Ronda 89: tokens del diseño "violeta nocturno" (DISEÑO UI PREMIUM - MENUS Y EDITORES.txt, sec. 1 y 3).
 * Colores, duraciones/curvas y nivel de efectos (2 completo, 1 reducido, 0 apagado; lowQuality -> reducido).
 */
class UITheme
{
    public static inline var BG_DEEP:FlxColor = 0xFF0F0B1A;
    public static inline var BG_MID:FlxColor = 0xFF1A1428;
    public static inline var PANEL:FlxColor = 0xFF211A33;
    public static inline var PANEL_RAISED:FlxColor = 0xFF2B2242;
    public static inline var BORDER:FlxColor = 0xFF3A2E5C;
    public static inline var ACCENT:FlxColor = 0xFFA855F7;
    public static inline var ACCENT_GLOW:FlxColor = 0xFFC084FC;
    public static inline var ACCENT_DEEP:FlxColor = 0xFF6D28D9;
    public static inline var TEXT:FlxColor = 0xFFEDE9FE;
    public static inline var TEXT_DIM:FlxColor = 0xFF9D8FC2;
    public static inline var OK:FlxColor = 0xFF4ADE80;
    public static inline var WARN:FlxColor = 0xFFFBBF24;
    public static inline var ERR:FlxColor = 0xFFF87171;

    public static inline var T_INSTANT:Float = 0.08;
    public static inline var T_FAST:Float = 0.15;
    public static inline var T_NORMAL:Float = 0.28;
    public static inline var T_SLOW:Float = 0.45;
    public static inline var T_SPRING:Float = 0.35;

    public static var E_INSTANT(get, never):Float->Float; static function get_E_INSTANT() return FlxEase.quadOut;
    public static var E_FAST(get, never):Float->Float; static function get_E_FAST() return FlxEase.cubeOut;
    public static var E_NORMAL(get, never):Float->Float; static function get_E_NORMAL() return FlxEase.expoOut;
    public static var E_SLOW(get, never):Float->Float; static function get_E_SLOW() return FlxEase.expoInOut;
    public static var E_SPRING(get, never):Float->Float; static function get_E_SPRING() return FlxEase.backOut;

    /** 2 completo, 1 reducido, 0 apagado. Se puede fijar desde opciones; por defecto sigue a lowQuality. */
    public static var effectsOverride:Int = -1;
    public static var effects(get, never):Int;
    static function get_effects():Int
    {
        if (effectsOverride >= 0) return effectsOverride;
        return ClientPrefs.lowQuality ? 1 : 2;
    }

    /** Lerp exponencial independiente de FPS (factor ~ 1 - e^(-k·dt)). */
    public static inline function damp(current:Float, target:Float, k:Float, dt:Float):Float
        return target + (current - target) * Math.exp(-k * dt);
}
