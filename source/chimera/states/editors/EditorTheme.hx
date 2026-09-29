package chimera.states.editors;

import flixel.FlxG;
import flixel.FlxSprite;
import flixel.util.FlxColor;
import chimera.backend.Paths;

/**
 * Paleta y fondo compartidos por todos los editores (Character, Week,
 * NoteSplash, MenuCharacter, Charting) — centralizado acá para que todos
 * se vean consistentes y cualquier ajuste visual futuro se haga en un
 * solo lugar.
 */
class EditorTheme
{
    public static inline var COL_BG:Int          = 0xFF1A1A24;
    public static inline var COL_PANEL:Int       = 0xFF242432;
    public static inline var COL_PANEL_EDGE:Int  = 0xFF8B3FE8;
    public static inline var COL_ACCENT:Int      = 0xFFB86BFF;
    public static inline var COL_TEXT:Int        = 0xFFEDEDF5;
    public static inline var COL_TEXT_DIM:Int    = 0xFF9A9AB0;
    public static inline var COL_SELECTED_BG:Int = 0xFF3D2A5C;
    public static inline var COL_OK:Int          = 0xFF6EFF9C;
    public static inline var COL_WARN:Int        = 0xFFFFC864;

    /**
     * Fondo compartido de todos los editores: assets/images/EFmg.png (o
     * el nombre que corresponda según Paths.image). Si el archivo no
     * existe, cae a un color sólido en vez de dejar el fondo invisible
     * (a diferencia de assets de gameplay, que si faltan quedan
     * transparentes a propósito — un editor sin fondo se ve "roto").
     */
    public static function buildBackground():FlxSprite
    {
        var bg = new FlxSprite(0, 0);
        var graphic = Paths.image("EFmg");
        var isRealImage = graphic != null && graphic.bitmap != null &&
            !(graphic.bitmap.width == 100 && graphic.bitmap.height == 100); // descarta el placeholder de Paths

        if (graphic != null && isRealImage)
        {
            bg.loadGraphic(graphic);
            bg.scale.set(FlxG.width / bg.width, FlxG.height / bg.height);
            bg.updateHitbox();
            bg.antialiasing = true;
        }
        else
        {
            bg.makeGraphic(FlxG.width, FlxG.height, COL_BG);
        }
        return bg;
    }

    /**
     * Diálogo de confirmación de salida genérico — antes ningún editor
     * preguntaba antes de salir con cambios sin guardar, arriesgando
     * perder trabajo por un ESC accidental. Reutiliza EditorQuickPanel
     * (2 botones reales) en vez de crear un sistema de UI paralelo.
     *
     * Uso típico en cualquier editor:
     *   if (FlxG.keys.justPressed.ESCAPE) {
     *       openSubState(EditorTheme.confirmExit(this, function() {
     *           FlxG.switchState(new EditorsMenuState());
     *       }));
     *       return;
     *   }
     */
    public static function confirmExit(opener:flixel.FlxState, onConfirm:Void->Void, ?message:String):chimera.states.editors.EditorQuickPanel
    {
        var panel = new chimera.states.editors.EditorQuickPanel(message != null ? message : "Hay cambios sin guardar. ¿Salir igual?");
        panel.setOpener(opener);
        panel.addButton("Salir sin guardar", COL_WARN, function() { onConfirm(); });
        panel.addButton("Cancelar (seguir editando)", COL_OK, function() {});
        return panel;
    }
}
