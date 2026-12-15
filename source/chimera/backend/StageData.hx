package chimera.backend;

import chimera.objects.Stage;

/**
 * backend.StageData de Psych: los scripts llaman getStageFile por reflexión (ZoomCamera.lua lee .defaultZoom).
 * Delega en Stage.loadStageData y devuelve el objeto crudo del JSON del stage.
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
