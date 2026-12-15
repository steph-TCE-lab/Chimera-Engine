package chimera.backend;

/**
 * Layout multikey de Chimera (1K-9K), calculado por fórmula en vez de tabla fija.
 *
 * - Escala y separación: hasta 4K todo a 1. Desde 5K la fila ocupa como máximo 5 anchos de nota
 *   (spacingMult = 5 / keyCount) y la nota mide un 12 % más que su hueco, con tope 1.
 * - Regla de dirección (desde 5K):
 *   - Izquierda: las 4 primeras columnas cantan 0, 1, 2, 3 (izquierda, abajo, arriba, derecha), sin girar.
 *   - Centro: en 9K la columna central canta 2 (arriba), sin girar y teñida.
 *   - Derecha: las diagonales. Cada una usa la misma skin y el mismo sing que la flecha normal,
 *     girada DIAGONAL_ANGLE grados en sentido horario (0 -> ↖, 1 -> ↙, 2 -> ↗, 3 -> ↘).
 *     Qué sings llevan las diagonales lo marca diagonalsFor(keyCount).
 * - Hasta 4K: cada columna canta según smallLayoutDir, sin girar.
 */
class MultikeyLayoutData
{
    public static inline var MAX_KEYS:Int = 9;
    static inline var ROW_WIDTH:Float = 5.0;
    static inline var NOTE_TO_GAP:Float = 1.12;
    static inline var DIAGONAL_ANGLE:Float = 45;

    static var _layouts:Array<KeyLayout> = null;

    public static function get(keyCount:Int):{scale:Float, spacingMult:Float}
    {
        var l = layoutFor(keyCount);
        return {scale: l.scale, spacingMult: l.spacing};
    }

    /** Columna que se tiñe (central de 9K). -1 = ninguna. */
    public static function tintColumn(keyCount:Int):Int
    {
        return (keyCount == 9) ? 4 : -1;
    }

    /** Skin (0-3) por columna para Note.mkSkin; null en 4K y fuera de rango. */
    public static function visualSkins(keyCount:Int):Array<Int>
    {
        if (keyCount == 4 || keyCount < 1 || keyCount > MAX_KEYS) return null;
        return layoutFor(keyCount).sing.copy();
    }

    /** Giro en grados por columna para Note.mkAngle; null hasta 4K y fuera de rango. */
    public static function visualAnglesFor(keyCount:Int):Array<Float>
    {
        if (keyCount <= 4 || keyCount > MAX_KEYS) return null;
        return layoutFor(keyCount).angles.copy();
    }

    public static function getSingDirectionIndex(keyCount:Int, col:Int):Int
    {
        if (keyCount <= 4) return (col >= 4) ? 2 : col % 4; // Columna extra (Leather/Voiid) canta UP
        if (keyCount > MAX_KEYS || col < 0 || col >= keyCount) return col % 4;
        return layoutFor(keyCount).sing[col];
    }

    /** Sings de las columnas diagonales (a la derecha) por conteo. */
    public static function diagonalsFor(keyCount:Int):Array<Int>
    {
        return switch (keyCount)
        {
            case 5: [2];
            case 6: [0, 2];
            case 7: [0, 1, 2];
            default: [0, 1, 2, 3];
        };
    }

    static function layoutFor(keyCount:Int):KeyLayout
    {
        if (_layouts == null) _layouts = [for (k in 1...MAX_KEYS + 1) build(k)];
        var k = keyCount;
        if (k < 1) k = 1;
        if (k > MAX_KEYS) k = MAX_KEYS;
        return _layouts[k - 1];
    }

    static function build(keyCount:Int):KeyLayout
    {
        var spacing:Float = (keyCount <= 4) ? 1.0 : Math.min(1.0, ROW_WIDTH / keyCount);
        var scale:Float = (keyCount <= 4) ? 1.0 : Math.min(1.0, spacing * NOTE_TO_GAP);
        scale = Math.round(scale * 100) / 100;
        spacing = Math.round(spacing * 1000) / 1000;

        var sing:Array<Int> = [];
        var angles:Array<Float> = [];

        if (keyCount <= 4)
        {
            for (col in 0...keyCount)
            {
                sing.push(smallLayoutDir(keyCount, col));
                angles.push(0);
            }
        }
        else
        {
            // Izquierda: 0, 1, 2, 3 sin girar.
            for (d in 0...4)
            {
                sing.push(d);
                angles.push(0);
            }
            // Central de 9K: arriba, sin girar.
            if (keyCount == 9)
            {
                sing.push(2);
                angles.push(0);
            }
            // Derecha: diagonales, misma skin y sing que la normal, giradas DIAGONAL_ANGLE.
            for (d in diagonalsFor(keyCount))
            {
                sing.push(d);
                angles.push(DIAGONAL_ANGLE);
            }
        }
        return {scale: scale, spacing: spacing, sing: sing, angles: angles};
    }

    static function smallLayoutDir(keyCount:Int, col:Int):Int
    {
        return switch (keyCount)
        {
            case 1: 2;
            case 2: (col == 0) ? 0 : 3;
            case 3: (col == 0) ? 0 : ((col == 1) ? 2 : 3);
            default: col % 4;
        };
    }
}

private typedef KeyLayout = {
    var scale:Float;
    var spacing:Float;
    var sing:Array<Int>;
    var angles:Array<Float>;
}
