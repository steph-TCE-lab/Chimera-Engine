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

	// Ronda 30: limites reales por seccion (paso real donde EMPIEZA cada
	// seccion del chart real, indice 0..song.notes.length-1) -- pedido
	// implicito de la guia real de Chart JSON/Conductor/BPM subida por el
	// usuario. Poblado real por mapBPMChanges() (unico punto real que ya
	// recorre todas las secciones); vacio real cuando ningun chart real
	// fue cargado todavia (ej. estados sin gameplay como menus) -- eso es
	// la señal real que MusicBeatState.updateStep() usa para decidir si
	// hay datos reales de seccion o debe caer al tamaño fijo real viejo
	// (Conductor.stepsPerSection). Se resetea real en PlayState.destroy()
	// al salir del gameplay, para que un estado real posterior (menu) no
	// herede limites reales de la cancion anterior.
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

	/**
	 * Ronda 30: BUG REAL CONFIRMADO contra la guia real de Chart JSON/
	 * Conductor subida por el usuario y contra el propio typedef real
	 * SwagSection (source/chimera/backend/Song.hx: "var lengthInSteps:Int;"
	 * -- campo real SIEMPRE presente en un chart Psych real, "sectionBeats"
	 * es el campo real OPCIONAL, casi nunca usado por charts reales de
	 * 0.6.3/0.7.x). Esta funcion (antes "getSectionBeats") solo leia
	 * "sectionBeats" (devolviendo 4 -> 16 pasos reales si faltaba, que es
	 * el caso real de la enorme mayoria de charts reales), IGNORANDO por
	 * completo "lengthInSteps" -- cualquier seccion real de un chart real
	 * con lengthInSteps != 16 (secciones reales de medio compas/doble
	 * compas, comunes en charts reales con ritmos no estandar) hacia que
	 * el mapa real de cambios de BPM (bpmChangeMap) y el tracking real de
	 * seccion (ver MusicBeatState.updateStep()) se desincronizaran del
	 * chart real a partir de ESA seccion -- goteando a camara/GF/
	 * mustHitSection/eventos por seccion equivocados el resto de la
	 * cancion real. Fix real: prioriza lengthInSteps real (siempre
	 * presente) sobre sectionBeats real (fallback real), sobre el
	 * default real fijo de 16.
	 */
	static function getSectionSteps(song:SwagSong, section:Int):Int
	{
		if (song.notes[section] == null) return stepsPerSection;
		var sec = song.notes[section];
		// Fix real de compilación (reportado por el usuario, hxcpp real):
		// "On static platforms, null can't be used as basic type Int" --
		// lengthInSteps/sectionBeats son Int reales (no Null<Int>) en el
		// typedef real SwagSection; comparar contra null ahi es invalido
		// real en un target static real (cpp). El chequeo "> 0" ya cubre
		// el caso real de campo ausente (Json.parse+cast real deja el
		// campo en 0 si no vino en el chart real) -- se quita el "!= null"
		// redundante real, mismo comportamiento real, sin warning real.
		if (sec.lengthInSteps > 0) return sec.lengthInSteps;
		if (sec.sectionBeats  > 0) return sec.sectionBeats * 4;
		return stepsPerSection;
	}

	/**
	 * Ronda 30: devuelve el indice REAL de seccion (0..song.notes.length-1)
	 * al que pertenece "step", usando los limites reales por seccion ya
	 * poblados por mapBPMChanges() (respeta lengthInSteps/sectionBeats
	 * reales de CADA seccion, no un tamaño fijo real). Devuelve -1 si
	 * sectionStepBoundaries esta vacio real (ningun chart real cargado
	 * todavia en esta sesion real de estado -- ej. menus) -- el llamador
	 * real (MusicBeatState.updateStep()) usa ese -1 como señal real para
	 * caer al comportamiento viejo real (tamaño fijo Conductor.
	 * stepsPerSection), sin cambiar nada para estados sin chart real.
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
			bpm: bpm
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