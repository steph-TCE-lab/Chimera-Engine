package chimera.backend;

import chimera.objects.Stage;

/**
 * Gap real confirmado (sesion 2026-09-20, auditoria Sarvente/Repented
 * 6.12, ZoomCamera.lua real de Psych, modo "Stage Zoom"): el script
 * estandar llama callMethodFromClass('backend.StageData', 'getStageFile',
 * [curStage]) y espera de vuelta el objeto crudo del JSON del stage
 * (para leer .defaultZoom y hacer zoom relativo, en vez de zoom
 * absoluto). No existia ninguna clase backend.StageData en Chimera —
 * resolveClassSafe('backend.StageData') fallaba, la funcion completa se
 * interrumpia con "Clase ... no encontrada".
 *
 * getStageFile delega directo en Stage.loadStageData (mismo parser real
 * ya usado por el constructor de Stage), asi que no duplica logica de
 * carga ni de paths de mod — solo expone el resultado a reflexion. El
 * valor real que devuelve Json.parse (via el cast a StageFile) es un
 * objeto anonimo real (TObject), que isPrimitiveSafe/sanitizeForLua ya
 * saben cruzar a Lua correctamente (ver fix de isPrimitiveSafe en
 * HScriptManager, misma sesion).
 */
class StageData
{
    public static function getStageFile(stageName:String):Dynamic
    {
        if (stageName == null || stageName.length == 0)
            stageName = chimera.states.PlayState.curStage;
        if (stageName == null || stageName.length == 0) return {};
        try
        {
            return Stage.loadStageData(stageName);
        }
        catch (e:Dynamic)
        {
            trace('[StageData] getStageFile("$stageName") error: $e');
            return {};
        }
    }
}
