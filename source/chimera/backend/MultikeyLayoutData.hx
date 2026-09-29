package chimera.backend;

/**
 * Tabla de layout por keyCount, portada de funkin.json (spec real de un
 * mod multikey maduro para Funkin'/Codename). Cubre 1K-9K con valores de
 * escala, spacing y offsets ya balanceados visualmente — reemplaza los
 * cálculos aproximados que había antes para 5K-9K en PlayState.spawnStrums.
 *
 * Los valores de "strumlineOffsets"/"holdNoteOffsets"/etc. del JSON
 * original están pensados para su propio sistema de renderizado (asset
 * paths, note styles con script hooks) que no existe en Chimera — de ahí
 * solo se adapta lo directamente aplicable a nuestro StrumNote/Note:
 * noteScale (escala del sprite) y noteSpacing (multiplicador de separación
 * entre columnas). El resto de campos quedan documentados por si en el
 * futuro se implementa hold covers / splash offsets configurables.
 */
class MultikeyLayoutData
{
    // index = keyCount - 1 (index 0 = 1K ... index 8 = 9K)
    public static var data:Array<{scale:Float, spacingMult:Float}> = [
        {scale: 1.0,  spacingMult: 1.0},   // 1K
        {scale: 1.0,  spacingMult: 1.0},   // 2K
        {scale: 1.0,  spacingMult: 1.0},   // 3K
        {scale: 1.0,  spacingMult: 1.0},   // 4K (vanilla, sin cambios)
        {scale: 0.95, spacingMult: 0.9},   // 5K
        {scale: 0.85, spacingMult: 0.75},  // 6K
        {scale: 0.80, spacingMult: 0.70},  // 7K
        {scale: 0.75, spacingMult: 0.65},  // 8K
        {scale: 0.65, spacingMult: 0.56},  // 9K
    ];

    public static function get(keyCount:Int):{scale:Float, spacingMult:Float}
    {
        var idx = keyCount - 1;
        if (idx < 0) idx = 0;
        if (idx >= data.length) idx = data.length - 1;
        return data[idx];
    }

    // Mapeo columna -> índice de dirección de canto (0=Left,1=Down,2=Up,
    // 3=Right), portado de funkin.json "singDirectionIndexes". Reemplaza
    // el "noteData % 4" genérico que usaba antes PlayState para decidir
    // qué animación de personaje reproducir en mania >4 — este mapeo real
    // está balanceado a mano (ej. en 6K, las columnas no ciclan 0,1,2,3,0,1
    // sino 0,2,3,0,1,3, pensado para que el gesto de canto se vea more
    // natural en cada layout).
    public static var singDirectionIndexes:Array<Array<Int>> = [
        [2],                       // 1K
        [0, 3],                    // 2K
        [0, 2, 3],                 // 3K
        [0, 1, 2, 3],              // 4K (vanilla, sin cambios)
        [0, 1, 2, 2, 3],           // 5K
        [0, 2, 3, 0, 1, 3],        // 6K
        [0, 2, 3, 2, 0, 1, 3],     // 7K
        [0, 1, 2, 3, 0, 1, 2, 3],  // 8K
        [0, 1, 2, 3, 2, 0, 1, 2, 3] // 9K
    ];

    // Ronda 98: giro visual (grados, horario) sobre la skin de singDirectionIndexes para que cada
    // columna apunte a una dirección propia en vez de repetir L/D/U/R. Repetidas -> diagonal (±45).
    // 9K usa las 8 direcciones y el centro repite ↑ (única columna sin dirección propia).
    public static var visualAngles:Array<Array<Float>> = [
        [0], [0, 0], [0, 0, 0], [0, 0, 0, 0],
        [0, 0, 0, 45, 0],                 // 5K: ← ↓ ↑ ↗ →
        [0, 0, 0, 45, 0, 45],             // 6K: ← ↑ → ↖ ↓ ↘
        [0, -45, 0, 0, -45, 0, 45],       // 7K: ← ↖ → ↑ ↙ ↓ ↘
        [0, 0, 0, 0, 45, 45, 45, 45],     // 8K: ← ↓ ↑ → ↖ ↙ ↗ ↘
        [0, 0, 0, 0, 0, 45, 45, 45, 45]   // 9K: ← ↓ ↑ → ↑ ↖ ↙ ↗ ↘
    ];

    /**
     * Ronda 107: columna central de 9K. Con las 8 direcciones ya usadas repetía la flecha ↑; se distingue con
     * un tono blanquecino (como la tecla central / "espacio" de los mods multikey). -1 = ninguna.
     */
    public static function tintColumn(keyCount:Int):Int return (keyCount == 9) ? 4 : -1;

    /** Ronda 98: tablas skin/giro por columna para Note.mkSkin/mkAngle (null en 4K). */
    public static function visualSkins(keyCount:Int):Array<Int>
    {
        if (keyCount == 4 || keyCount < 1 || keyCount > singDirectionIndexes.length) return null;
        return singDirectionIndexes[keyCount - 1].copy();
    }

    public static function visualAnglesFor(keyCount:Int):Array<Float>
    {
        if (keyCount <= 4 || keyCount > visualAngles.length) return null;
        return visualAngles[keyCount - 1].copy();
    }

    /**
     * Devuelve el índice de dirección de canto (0-3, para usar contra
     * Note.directionArray) que corresponde a la columna `col` de un chart
     * con `keyCount` teclas. Para keyCount<=4 es idéntico al índice
     * directo de columna (comportamiento vanilla sin cambios).
     */
    public static function getSingDirectionIndex(keyCount:Int, col:Int):Int
    {
        if (keyCount <= 4) return (col >= 4) ? 2 : col % 4; // Ronda 85: columna extra (Leather/Voiid) canta UP
        var idx = keyCount - 1;
        if (idx < 0 || idx >= singDirectionIndexes.length) return col % 4;
        var table = singDirectionIndexes[idx];
        if (col < 0 || col >= table.length) return col % 4;
        return table[col];
    }
}
