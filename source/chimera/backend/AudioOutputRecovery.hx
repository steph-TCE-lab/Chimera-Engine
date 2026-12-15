package chimera.backend;

#if (windows && cpp && lime_openal)
import flixel.FlxG;
import haxe.Timer;
import haxe.ds.WeakMap;
import lime.math.Vector4;
import lime.media.AudioBuffer;
import lime.media.AudioSource;
import lime.media.openal.AL;
import lime.media.openal.ALC;
import lime.media.openal.ALContext;
import lime.media.openal.ALDevice;

private typedef AudioSourceState =
{
    var time:Int;
    var gain:Float;
    var pitch:Float;
    var position:Vector4;
    var playing:Bool;
}
#end

#if (windows && cpp && lime_openal)
@:cppFileCode('
#ifndef NOMINMAX
#define NOMINMAX
#endif
#include <windows.h>
#include <mmdeviceapi.h>
#include <propsys.h>
#pragma comment(lib, "Ole32.lib")
static ::String chimera_default_audio_endpoint() {
    HRESULT initialized = CoInitializeEx(nullptr, COINIT_APARTMENTTHREADED);
    if (FAILED(initialized) && initialized != RPC_E_CHANGED_MODE) return ::String();
    IMMDeviceEnumerator *enumerator = nullptr;
    IMMDevice *device = nullptr;
    LPWSTR id = nullptr;
    ::String result;
    HRESULT status = CoCreateInstance(__uuidof(MMDeviceEnumerator), nullptr, CLSCTX_INPROC_SERVER,
        __uuidof(IMMDeviceEnumerator), reinterpret_cast<void **>(&enumerator));
    if (SUCCEEDED(status)) {
        status = enumerator->GetDefaultAudioEndpoint(eRender, eMultimedia, &device);
        if (status == HRESULT_FROM_WIN32(ERROR_NOT_FOUND)) result = ::String("");
        else if (SUCCEEDED(status) && SUCCEEDED(device->GetId(&id))) result = ::String(id);
    }
    if (id != nullptr) CoTaskMemFree(id);
    if (device != nullptr) device->Release();
    if (enumerator != nullptr) enumerator->Release();
    if (SUCCEEDED(initialized)) CoUninitialize();
    return result;
}
static ::Array< ::String > chimera_active_audio_outputs() {
    auto names = ::Array_obj< ::String >::__new(0);
    HRESULT initialized = CoInitializeEx(nullptr, COINIT_APARTMENTTHREADED);
    if (FAILED(initialized) && initialized != RPC_E_CHANGED_MODE) return names;
    IMMDeviceEnumerator *enumerator = nullptr;
    IMMDeviceCollection *outputs = nullptr;
    const PROPERTYKEY friendlyName = {{0xa45c254e, 0xdf1c, 0x4efd, {0x80, 0x20, 0x67, 0xd1, 0x46, 0xa8, 0x50, 0xe0}}, 14};
    HRESULT status = CoCreateInstance(__uuidof(MMDeviceEnumerator), nullptr, CLSCTX_INPROC_SERVER,
        __uuidof(IMMDeviceEnumerator), reinterpret_cast<void **>(&enumerator));
    if (SUCCEEDED(status) && SUCCEEDED(enumerator->EnumAudioEndpoints(eRender, DEVICE_STATE_ACTIVE, &outputs))) {
        UINT count = 0;
        outputs->GetCount(&count);
        for (UINT i = 0; i < count; i++) {
            IMMDevice *device = nullptr;
            IPropertyStore *properties = nullptr;
            if (FAILED(outputs->Item(i, &device))) continue;
            if (SUCCEEDED(device->OpenPropertyStore(STGM_READ, &properties))) {
                PROPVARIANT value;
                PropVariantInit(&value);
                if (SUCCEEDED(properties->GetValue(friendlyName, &value)) && value.vt == VT_LPWSTR && value.pwszVal)
                    names->push(::String(value.pwszVal));
                PropVariantClear(&value);
                properties->Release();
            }
            device->Release();
        }
    }
    if (outputs != nullptr) outputs->Release();
    if (enumerator != nullptr) enumerator->Release();
    if (SUCCEEDED(initialized)) CoUninitialize();
    return names;
}
')
@:access(lime.media.AudioBuffer)
@:access(lime.media.AudioSource)
@:access(lime._internal.backend.native.NativeAudioSource)
#end
class AudioOutputRecovery
{
    #if (windows && cpp && lime_openal)
    static inline final CONNECTED:Int = 0x313;
    static inline final POLL_INTERVAL:Float = 0.20;
    static inline final RETRY_INTERVAL:Float = 1.25;

    static final buffers = new WeakMap<AudioBuffer, Bool>();
    static final sources = new WeakMap<AudioSource, AudioSourceState>();
    static final suspended = new WeakMap<AudioSource, AudioSourceState>();
    static var nextPoll:Float = 0;
    static var nextRetry:Float = 0;
    static var selectedDefault:String;
    static var canDetectDisconnect:Null<Bool>;
    static var watching:Bool = false;
    static var waiting:Bool = false;
    static var startupChoiceChecked:Bool = false;
    static var retryReported:Bool = false;

    public static function registerSource(source:AudioSource):Void
    {
        if (source.buffer != null) buffers.set(source.buffer, true);
        if (!sources.exists(source)) sources.set(source, null);
    }

    static function capture(source:AudioSource):AudioSourceState
    {
        return {
            time: source.currentTime,
            gain: source.gain,
            pitch: source.pitch,
            position: source.position,
            playing: source.__backend.playing
        };
    }

    static function currentDefault():String
    {
        var windowsEndpoint:String = untyped __cpp__("chimera_default_audio_endpoint()");
        if (windowsEndpoint != null) return windowsEndpoint;
        var allDevices = ALC.getString(null, ALC.DEFAULT_ALL_DEVICES_SPECIFIER);
        return allDevices != null && allDevices.length > 0 ? allDevices : ALC.getString(null, ALC.DEFAULT_DEVICE_SPECIFIER);
    }

    static function isConnected(device:ALDevice):Bool
    {
        if (device == null) return false;
        if (canDetectDisconnect == null)
        {
            var extensions = ALC.getString(device, ALC.EXTENSIONS);
            canDetectDisconnect = extensions != null && extensions.split(" ").contains("ALC_EXT_disconnect");
        }
        if (!canDetectDisconnect) return true;
        var value = ALC.getIntegerv(device, CONNECTED, 1);
        return value == null || value.length == 0 || value[0] != 0;
    }

    static function poll():Void
    {
        var now = Timer.stamp();
        if (now < nextPoll) return;
        nextPoll = now + POLL_INTERVAL;

        try
        {
            var context = ALC.getCurrentContext();
            var device = context != null ? ALC.getContextsDevice(context) : null;
            var connected = isConnected(device);
            var preferred = currentDefault();
            if (connected && selectedDefault == null) selectedDefault = preferred;
            if (connected && !startupChoiceChecked)
            {
                startupChoiceChecked = true;
                if (ClientPrefs.audioOutput != "" && !selectOutput(ClientPrefs.audioOutput))
                {
                    ClientPrefs.audioOutput = "";
                    ClientPrefs.saveSettings();
                }
                return;
            }
            var defaultChanged = ClientPrefs.audioOutput == "" && preferred != null && preferred.length > 0 && preferred != selectedDefault;

            if (!connected)
            {
                if (!waiting) trace("[AudioOutputRecovery] Dispositivo perdido. Esperando la salida predeterminada de Windows.");
                waiting = true;
                for (source in sources.keys())
                {
                    if (source.__backend.handle == null || suspended.exists(source)) continue;
                    var state = sources.get(source);
                    if (state == null) state = capture(source);
                    else state.playing = source.__backend.playing;
                    suspended.set(source, state);
                    if (state.playing) source.pause();
                }
            }
            else if (!waiting)
            {
                for (source in sources.keys())
                    if (source.__backend.handle != null && source.__backend.playing) sources.set(source, capture(source));
            }

            if ((!connected || defaultChanged || waiting) && now >= nextRetry)
            {
                nextRetry = now + RETRY_INTERVAL;
                if (preferred != "" && switchToDefault(context, device))
                {
                    selectedDefault = preferred;
                    canDetectDisconnect = null;
                    waiting = false;
                    retryReported = false;
                    if (ClientPrefs.audioOutput != "")
                    {
                        ClientPrefs.audioOutput = "";
                        ClientPrefs.saveSettings();
                    }
                }
                else if (!retryReported)
                {
                    retryReported = true;
                    trace("[AudioOutputRecovery] La salida predeterminada aún no está disponible.");
                }
            }
        }
        catch (e:Dynamic)
        {
            if (!retryReported)
            {
                retryReported = true;
                trace('[AudioOutputRecovery] No se pudo recuperar la salida: $e');
            }
        }
    }

    static function switchToDefault(previousContext:ALContext, previousDevice:ALDevice, output:String = ""):Bool
    {
        var device = openOutput(output);
        if (device == null) return false;
        var context = ALC.createContext(device);
        if (context == null)
        {
            ALC.closeDevice(device);
            return false;
        }
        if (!ALC.makeContextCurrent(context))
        {
            ALC.destroyContext(context);
            ALC.closeDevice(device);
            return false;
        }
        if (previousContext != null && !ALC.makeContextCurrent(previousContext))
        {
            ALC.makeContextCurrent(null);
            ALC.destroyContext(context);
            ALC.closeDevice(device);
            return false;
        }

        var transfer:Array<{source:AudioSource, state:AudioSourceState}> = [];
        for (source in sources.keys())
        {
            if (source.__backend.handle == null) continue;
            var state = suspended.get(source);
            if (state == null) state = capture(source);
            transfer.push({source: source, state: state});
        }

        for (item in transfer) item.source.dispose();
        for (buffer in buffers.keys())
        {
            if (buffer.__srcBuffer == null) continue;
            AL.deleteBuffer(buffer.__srcBuffer);
            buffer.__srcBuffer = null;
        }

        if (!ALC.makeContextCurrent(context))
        {
            ALC.makeContextCurrent(previousContext);
            ALC.destroyContext(context);
            ALC.closeDevice(device);
            restoreSources(transfer, false);
            return false;
        }
        if (previousContext != null) ALC.destroyContext(previousContext);
        if (previousDevice != null) ALC.closeDevice(previousDevice);

        ALC.processContext(context);
        restoreSources(transfer, true);
        suspended.clear();
        trace('[AudioOutputRecovery] Salida activa: ${ALC.getString(device, ALC.DEVICE_SPECIFIER)}. Fuentes transferidas: ${transfer.length}.');
        return true;
    }

    static function openOutput(name:String):ALDevice
    {
        if (name == "") return ALC.openDevice();
        for (candidate in [name, "OpenAL Soft on " + name])
        {
            var device = ALC.openDevice(candidate);
            if (device == null) continue;
            var actual = ALC.getString(device, ALC.DEVICE_SPECIFIER);
            if (actual == name || actual == "OpenAL Soft on " + name) return device;
            ALC.closeDevice(device);
        }
        return null;
    }

    static function restoreSources(transfer:Array<{source:AudioSource, state:AudioSourceState}>, resume:Bool):Void
    {
        for (item in transfer)
        {
            try
            {
                var source = item.source;
                var state = item.state;
                source.__backend.init();
                if (source.__backend.handle == null) continue;
                source.__backend.completed = false;
                source.gain = state.gain;
                source.pitch = state.pitch > 0 ? state.pitch : 1;
                source.position = state.position;
                if (state.playing && (resume || !waiting)) source.play();
                source.currentTime = Std.int(Math.max(0, Math.min(state.time, source.length - 1)));
                sources.set(source, state);
            }
            catch (e:Dynamic) { trace('[AudioOutputRecovery] No se pudo restaurar una fuente: $e'); }
        }
    }
    #end

    public static function availableOutputs():Array<String>
    {
        var choices = [""];
        #if (windows && cpp && lime_openal)
        var names:Array<String> = untyped __cpp__("chimera_active_audio_outputs()");
        for (name in names)
            if (name != null && name.length > 0 && !choices.contains(name)) choices.push(name);
        #end
        return choices;
    }

    public static function selectOutput(name:String):Bool
    {
        #if (windows && cpp && lime_openal)
        try
        {
            var context = ALC.getCurrentContext();
            var device = context != null ? ALC.getContextsDevice(context) : null;
            if (!switchToDefault(context, device, name)) return false;
            selectedDefault = currentDefault();
            canDetectDisconnect = null;
            startupChoiceChecked = true;
            waiting = false;
            retryReported = false;
            ClientPrefs.audioOutput = name;
            return true;
        }
        catch (e:Dynamic) { trace('[AudioOutputRecovery] Error al cambiar de salida: $e'); }
        #end
        return false;
    }

    public static function start():Void
    {
        #if (windows && cpp && lime_openal)
        if (watching) return;
        watching = true;
        FlxG.signals.preUpdate.add(poll);
        #end
    }

    public static function waitingForDevice():Bool
    {
        #if (windows && cpp && lime_openal)
        return waiting;
        #else
        return false;
        #end
    }
}

