package chimera.objects;

import flixel.FlxCamera;
import flixel.group.FlxGroup.FlxTypedGroup;

@:access(flixel.FlxBasic)
@:access(flixel.FlxCamera)
class NoteLayerGroup extends FlxTypedGroup<Note>
{
	override public function draw():Void
	{
		final oldDefaultCameras = FlxCamera._defaultCameras;
		if (_cameras != null)
			FlxCamera._defaultCameras = _cameras;

		for (note in members)
		{
			if (note != null && note.exists && note.visible && note.isSustainNote)
				note.draw();
		}

		for (note in members)
		{
			if (note != null && note.exists && note.visible && !note.isSustainNote)
				note.draw();
		}

		FlxCamera._defaultCameras = oldDefaultCameras;
	}
}
