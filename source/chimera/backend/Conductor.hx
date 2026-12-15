// Modificado por m28KING para Chimera Engine. Deriva de source/backend/Conductor.hx de Psych Engine (Apache License 2.0); ver THIRD_PARTY_NOTICES.md.
package chimera.backend;

import chimera.backend.Song.SwagSong;

typedef BPMChangeEvent = {
	var stepTime:Int;
	var songTime:Float;
	var bpm:Float;
	@:optional var stepCrochet:Float;
}

class Conductor
{
	public static var bpm:Float = 100;
	public static var crochet:Float = ((60 / 100) * 1000);
	public static var stepCrochet:Float = crochet / 4;
	public static var songPosition:Float = 0;
	public static var lastSongPos:Float = 0;
	public static var offset:Float = 0;

	public static var stepsPerSection:Int = 16;
	public static var beatsPerSection:Int = 4;

	public static var safeFrames:Int = 10;
	public static var safeZoneOffset:Float = (safeFrames / 60) * 1000;
	public static var timeScale:Float = 4;

	public static var bpmChangeMap:Array<BPMChangeEvent> = [];

	/** BPM con el que arranca el chart (song.bpm); base de getStepFromTime antes del primer cambio. */
	public static var mapInitialBpm:Float = 0;

	// Paso donde empieza cada sección del chart. Lo llena mapBPMChanges() y se vacía en PlayState.destroy().
	// Vacío = sin chart cargado: MusicBeatState.updateStep() usa Conductor.stepsPerSection.
	public static var sectionStepBoundaries:Array<Int> = [];

	public static function changeBPM(newBpm:Float, recalcOffset:Bool = false):Void
	{
		bpm = newBpm;
		crochet = (60 / bpm) * 1000;
		stepCrochet = crochet / 4;
	}

	public static function mapBPMChanges(song:SwagSong):Void
	{
		bpmChangeMap = [];
		sectionStepBoundaries = [];
		if (song == null || song.notes == null) return;

		var curBPM:Float = song.bpm;
		mapInitialBpm = song.bpm;
		var totalSteps:Int = 0;
		var totalPos:Float = 0;

		for (i in 0...song.notes.length)
		{
			sectionStepBoundaries.push(totalSteps);

			if (song.notes[i].changeBPM && song.notes[i].bpm != curBPM)
			{
				curBPM = song.notes[i].bpm;
				var event:BPMChangeEvent = {
					stepTime: totalSteps,
					songTime: totalPos,
					bpm: curBPM
				};
				bpmChangeMap.push(event);
			}

			var deltaSteps:Int = getSectionSteps(song, i);
			totalSteps += deltaSteps;
			totalPos += ((60 / curBPM) * 1000 / 4) * deltaSteps;
		}
	}

	static function getSectionSteps(song:SwagSong, section:Int):Int
	{
		if (song.notes[section] == null) return stepsPerSection;
		var sec = song.notes[section];
		// lengthInSteps y sectionBeats son Int no anulables en cpp: un campo ausente queda en 0 tras Json.parse + cast,
		// por eso se compara con > 0 y no con null.
		if (sec.lengthInSteps > 0) return sec.lengthInSteps;
		if (sec.sectionBeats  > 0) return sec.sectionBeats * 4;
		return stepsPerSection;
	}

	/**
	 * Índice de sección al que pertenece step, según sectionStepBoundaries. Devuelve -1 si está vacío (sin chart
	 * cargado); MusicBeatState.updateStep() cae entonces a Conductor.stepsPerSection.
	 */
	public static function getSectionFromStep(step:Int):Int
	{
		if (sectionStepBoundaries.length == 0) return -1;
		var result:Int = 0;
		for (i in 0...sectionStepBoundaries.length)
		{
			if (step >= sectionStepBoundaries[i]) result = i;
			else break;
		}
		return result;
	}

	public static function getBPMFromStep(step:Float):Float
	{
		var lastChange:BPMChangeEvent = {
			stepTime: 0,
			songTime: 0,
			bpm: bpm
		};

		for (i in 0...bpmChangeMap.length)
		{
			if (bpmChangeMap[i].stepTime <= step)
				lastChange = bpmChangeMap[i];
		}
		return lastChange.bpm;
	}

	public static function getStepFromTime(time:Float):Float
	{
		var step:Float = 0;
		var lastChange:BPMChangeEvent = {
			stepTime: 0,
			songTime: 0,
			bpm: (mapInitialBpm > 0 && bpmChangeMap.length > 0 ? mapInitialBpm : bpm)
		};

		for (change in bpmChangeMap)
		{
			if (change.songTime <= time)
				lastChange = change;
		}

		step = lastChange.stepTime + (time - lastChange.songTime) / (60000 / lastChange.bpm / 4);
		return step;
	}

	public static function getTimeFromStep(step:Float):Float
	{
		var time:Float = 0;
		var lastChange:BPMChangeEvent = {
			stepTime: 0,
			songTime: 0,
			bpm: bpm
		};

		for (change in bpmChangeMap)
		{
			if (change.stepTime <= step)
				lastChange = change;
		}

		time = lastChange.songTime + (step - lastChange.stepTime) * (60000 / lastChange.bpm / 4);
		return time;
	}
}