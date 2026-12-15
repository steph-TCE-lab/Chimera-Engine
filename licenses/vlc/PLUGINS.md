# Plugins de LibVLC 3.0.18 en Chimera (Windows x64)

La licencia de cada plugin es la que declara su propia DLL (símbolo `vlc_entry_license__3_0_0f`). El payload original de hxCodec 3.0.2 trae 364 plugins (330 LGPL-2.1-or-later y 34 GPL-2.0-or-later) y 2 JAR de libbluray. La build conserva los de `tools/vlc/vlc-plugins.txt`.

## Conservados (75, todos LGPL-2.1-or-later)

- **access**: filesystem, idummy
- **audio_filter**: audio_format, gain, remap, scaletempo_pitch, scaletempo, simple_channel_mixer, speex_resampler, trivial_channel_mixer, ugly_resampler
- **audio_mixer**: float_mixer, integer_mixer
- **audio_output**: adummy, directsound, mmdevice, wasapi, waveout
- **codec**: araw, avcodec, d3d11va, ddummy, dxva2, flac, mpg123, opus, vorbis
- **d3d11**: direct3d11_filters
- **d3d9**: direct3d9_filters
- **demux**: avi, es, flacsys, h26x, mkv, mp4, ogg, ps, ts, wav
- **packetizer**: packetizer_copy, packetizer_flac, packetizer_h264, packetizer_hevc, packetizer_mpeg4audio, packetizer_mpeg4video, packetizer_mpegaudio, packetizer_mpegvideo
- **stream_filter**: cache_block, cache_read, prefetch, skiptags
- **text_renderer**: tdummy
- **video_chroma**: chain, grey_yuv, i420_10_p010, i420_nv12, i420_rgb_mmx, i420_rgb, i420_rgb_sse2, i420_yuy2_mmx, i420_yuy2, i420_yuy2_sse2, i422_i420, i422_yuy2_mmx, i422_yuy2, i422_yuy2_sse2, rv32, swscale, yuvp, yuy2_i420, yuy2_i422
- **video_filter**: deinterlace, transform
- **video_output**: vdummy, vmem

## Quitados con licencia GPL-2.0-or-later (34)

- **access**: access_realrtsp, dshow
- **audio_filter**: dolby_surround_decoder, headphone_channel_mixer, mono
- **codec**: t140, x26410b, x264, x265
- **control**: dummy, gestures, hotkeys, netsync, ntservice, oldrc, win_hotkeys, win_msg
- **demux**: mpc, real
- **gui**: qt, skins2
- **logger**: file_logger
- **lua**: lua
- **misc**: audioscrobbler, export, logger, stats, vod_rtsp
- **services_discovery**: mediadirs, podcast, sap
- **stream_out**: stream_out_cycle, stream_out_rtp
- **video_filter**: rotate

## Quitados con licencia LGPL-2.1-or-later (255)

No hacen falta para reproducir archivos locales en el juego (red, streaming, discos, grabación, interfaz, efectos, subtítulos y formatos poco usados). Se pueden restaurar sin cambiar la licencia del paquete.

- **access**: access_concat, access_imem, access_mms, access_srt, access_wasapi, attachment, cdda, dcp, dtv, dvdnav, dvdread, ftp, https, http, imem, libbluray, live555, nfs, rist, rtp, satip, screen, sdp, sftp, shm, smb, tcp, timecode, udp, vcd, vdr, vnc
- **access_output**: access_output_dummy, access_output_file, access_output_http, access_output_livehttp, access_output_rist, access_output_shout, access_output_srt, access_output_udp
- **audio_filter**: audiobargraph_a, chorus_flanger, compressor, equalizer, karaoke, mad, normvol, param_eq, samplerate, spatialaudio, spatializer, stereo_widen, tospdif
- **audio_output**: afile, amem
- **codec**: a52, adpcm, aes3, aom, aribsub, cc, cdg, crystalhd, cvdsub, dav1d, dca, dmo, dvbsub, edummy, faad, fluidsynth, g711, jpeg, kate, libass, libmpeg2, lpcm, mft, oggspots, png, qsv, rawvideo, rtpvideo, schroedinger, scte18, scte27, sdl_image, spdif, speex, spudec, stl, subsdec, substx3g, subsusf, svcdsub, textst, theora, ttml, twolame, uleaddvaudio, vpx, webvtt, zvbi
- **demux**: adaptive, aiff, asf, au, caf, demuxdump, demux_cdg, demux_chromecast, demux_stl, diracsys, directory_demux, gme, image, mjpeg, mod, mpgv, noseek, nsc, nsv, nuv, playlist, pva, rawaud, rawdv, rawvid, sid, smf, subtitle, tta, ty, vc1, vobsub, voc, xa
- **keystore**: file_keystore, memory_keystore
- **logger**: console_logger
- **meta_engine**: folder, taglib
- **misc**: addonsfsstorage, addonsvorepository, fingerprinter, gnutls, xml
- **mux**: mux_asf, mux_avi, mux_dummy, mux_mp4, mux_mpjpeg, mux_ogg, mux_ps, mux_ts, mux_wav
- **packetizer**: packetizer_a52, packetizer_av1, packetizer_dirac, packetizer_dts, packetizer_mlp, packetizer_vc1
- **services_discovery**: microdns, upnp, windrive
- **spu**: audiobargraph_v, logo, marq, mosaic, remoteosd, rss, subsdelay
- **stream_extractor**: archive
- **stream_filter**: adf, aribcam, hds, inflate, record
- **stream_out**: stream_out_autodel, stream_out_bridge, stream_out_chromaprint, stream_out_chromecast, stream_out_delay, stream_out_description, stream_out_display, stream_out_dummy, stream_out_duplicate, stream_out_es, stream_out_gather, stream_out_mosaic_bridge, stream_out_record, stream_out_setid, stream_out_smem, stream_out_standard, stream_out_stats, stream_out_transcode
- **text_renderer**: freetype, sapi
- **video_filter**: adjust, alphamask, anaglyph, antiflicker, ball, blendbench, blend, bluescreen, canvas, colorthres, croppadd, edgedetection, erase, extract, fps, freeze, gaussianblur, gradfun, gradient, grain, hqdn3d, invert, magnify, mirror, motionblur, motiondetect, oldmovie, posterize, postproc, psychedelic, puzzle, ripple, scale, scene, sepia, sharpen, vhs, wave
- **video_output**: caca, direct3d11, direct3d9, directdraw, drawable, flaschen, glwin32, gl, wgl, wingdi, winhibit, yuv
- **video_splitter**: clone, panoramix, wall
- **visualization**: glspectrum, goom, projectm, visual

También se quitan `access/libbluray-j2se-1.3.2.jar` y `access/libbluray-awt-j2se-1.3.2.jar` (menús BD-J de libbluray).
