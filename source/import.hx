#if !macro

#if (desktop && LINC_LUAJIT)
import llua.*;
import llua.Lua;
#end

#if HSCRIPT_ALLOWED
import hscript.Parser;
import hscript.Interp;
#end

#if sys
import sys.*;
import sys.io.*;
#elseif js
import js.html.*;
#end

import chimera.backend.Paths;
import chimera.backend.Controls;
import chimera.backend.CoolUtil;
import chimera.backend.ClientPrefs;
import chimera.backend.Conductor;
import chimera.backend.AudioManager;
import chimera.backend.AudioAnalyzer;
import chimera.backend.CacheManager;
import chimera.backend.ColorSwap;
import chimera.backend.EventSystem;
import chimera.backend.Highscore;
import chimera.backend.Mods;
import chimera.backend.ModScriptManager;
import chimera.backend.NotesData;
import chimera.backend.NoteType;
import chimera.backend.RatingData;
import chimera.backend.ShaderHelper;
import chimera.backend.ShaderManager;
import chimera.backend.Song;
import chimera.backend.WeekData;

#if HSCRIPT_ALLOWED
import chimera.scripts.HScriptManager;
import chimera.scripts.HScript;
#end
#if (desktop && LINC_LUAJIT)
import chimera.scripts.LuaRuntime;
#end

import chimera.states.MusicBeatState;
import chimera.states.MusicBeatSubState;
import chimera.states.PlayState;
import chimera.states.LoadingState;

import chimera.objects.Character;
import chimera.objects.Note;
import chimera.objects.StrumNote;
import chimera.objects.Stage;
import chimera.objects.BGSprite;
import chimera.objects.NoteSplash;
import chimera.objects.SwagCamera;
import chimera.objects.CharacterTrail;
import chimera.objects.VideoSprite;

import chimera.ui.HealthIcon;
import chimera.ui.FPSCounter;
import chimera.ui.AttachedSprite;
import chimera.ui.CustomFadeTransition;

import chimera.utils.TextFixer;

import chimera.core.Init;

import flixel.FlxG;
import flixel.FlxSprite;
import flixel.FlxCamera;
import flixel.FlxState;
import flixel.FlxSubState;
import flixel.FlxBasic;
import flixel.FlxObject;
import flixel.math.FlxMath;
import flixel.math.FlxPoint;
import flixel.util.FlxColor;
import flixel.util.FlxTimer;
import flixel.util.FlxSave;
import flixel.text.FlxText;
import flixel.sound.FlxSound;
import flixel.tweens.FlxEase;
import flixel.tweens.FlxTween;
import flixel.group.FlxGroup;
import flixel.group.FlxSpriteGroup;
import flixel.group.FlxGroup.FlxTypedGroup;
import flixel.graphics.FlxGraphic;
import flixel.graphics.frames.FlxAtlasFrames;
import flixel.input.keyboard.FlxKey;

using StringTools;

#end
