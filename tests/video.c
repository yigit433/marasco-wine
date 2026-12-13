// Decodes a file and checks it: the picture is red in the first second and blue in the second one, and there is sound.
// Usage: video.exe mf|ds <file>
#define COBJMACROS
#define INITGUID
#include <windows.h>
#include <mfapi.h>
#include <mfidl.h>
#include <mfreadwrite.h>
#include <dshow.h>
#include <stdio.h>

static void check(HRESULT hr, const char *what) { if (FAILED(hr)) { printf("%s: %08lx\n", what, hr); fflush(stdout); ExitProcess(1); } }

static int media_foundation(const WCHAR *path)
{
    IMFAttributes *attributes; IMFSourceReader *reader; IMFMediaType *type;
    int red = 0, blue = 0, other = 0; double audio = 0, peak = 0;
    check(MFStartup(MF_VERSION, 0), "MFStartup");
    MFCreateAttributes(&attributes, 1);
    IMFAttributes_SetUINT32(attributes, &MF_SOURCE_READER_ENABLE_VIDEO_PROCESSING, TRUE);
    check(MFCreateSourceReaderFromURL(path, attributes, &reader), "open");
    MFCreateMediaType(&type);
    IMFMediaType_SetGUID(type, &MF_MT_MAJOR_TYPE, &MFMediaType_Video); IMFMediaType_SetGUID(type, &MF_MT_SUBTYPE, &MFVideoFormat_RGB32);
    check(IMFSourceReader_SetCurrentMediaType(reader, MF_SOURCE_READER_FIRST_VIDEO_STREAM, NULL, type), "video type");
    MFCreateMediaType(&type);
    IMFMediaType_SetGUID(type, &MF_MT_MAJOR_TYPE, &MFMediaType_Audio); IMFMediaType_SetGUID(type, &MF_MT_SUBTYPE, &MFAudioFormat_PCM);
    IMFMediaType_SetUINT32(type, &MF_MT_AUDIO_BITS_PER_SAMPLE, 16);
    check(IMFSourceReader_SetCurrentMediaType(reader, MF_SOURCE_READER_FIRST_AUDIO_STREAM, NULL, type), "audio type");
    for (int audio_pass = 0; audio_pass < 2; audio_pass++)
        for (;;)
        {
            DWORD stream, flags, length; LONGLONG time; IMFSample *sample = NULL; IMFMediaBuffer *buffer; BYTE *data;
            check(IMFSourceReader_ReadSample(reader, audio_pass ? MF_SOURCE_READER_FIRST_AUDIO_STREAM : MF_SOURCE_READER_FIRST_VIDEO_STREAM,
                                             0, &stream, &flags, &time, &sample), "read");
            if (flags & MF_SOURCE_READERF_ENDOFSTREAM) break;
            if (!sample) continue;
            IMFSample_ConvertToContiguousBuffer(sample, &buffer); IMFMediaBuffer_Lock(buffer, &data, NULL, &length);
            if (audio_pass) { audio += length; for (DWORD i = 0; i + 1 < length; i += 2) if (abs(*(short *)(data + i)) > peak) peak = abs(*(short *)(data + i)); }
            else
            {
                BYTE *p = data + length / 8 * 4 + 640;  // a pixel near the middle: B, G, R
                if (p[2] > 180 && p[0] < 80) red++; else if (p[0] > 180 && p[2] < 80) blue++; else other++;
            }
            IMFMediaBuffer_Unlock(buffer); IMFMediaBuffer_Release(buffer); IMFSample_Release(sample);
        }
    printf("mf: %d red, %d blue, %d other frames, %.0f bytes of sound, peak %.0f\n", red, blue, other, audio, peak);
    return red >= 23 && blue >= 23 && !other && audio > 100000 && peak > 500 ? 0 : 1;
}

static int direct_show(const WCHAR *path)
{
    IGraphBuilder *graph; IMediaControl *control; IMediaEvent *event; IMediaSeeking *seeking; IBasicVideo *video; IVideoWindow *window;
    LONG code = 0, width = 0, height = 0; LONGLONG duration = 0;
    check(CoCreateInstance(&CLSID_FilterGraph, NULL, CLSCTX_INPROC_SERVER, &IID_IGraphBuilder, (void **)&graph), "graph");
    check(IGraphBuilder_RenderFile(graph, path, NULL), "render");
    IGraphBuilder_QueryInterface(graph, &IID_IMediaControl, (void **)&control); IGraphBuilder_QueryInterface(graph, &IID_IMediaEvent, (void **)&event);
    IGraphBuilder_QueryInterface(graph, &IID_IMediaSeeking, (void **)&seeking); IGraphBuilder_QueryInterface(graph, &IID_IBasicVideo, (void **)&video);
    IGraphBuilder_QueryInterface(graph, &IID_IVideoWindow, (void **)&window);
    IMediaSeeking_GetDuration(seeking, &duration); check(IBasicVideo_GetVideoSize(video, &width, &height), "size");
    check(IMediaControl_Run(control), "run");
    DWORD start = GetTickCount();
    while (GetTickCount() - start < 15000 && !code) { MSG m; while (PeekMessageW(&m, 0, 0, 0, PM_REMOVE)) DispatchMessageW(&m); IMediaEvent_WaitForCompletion(event, 20, &code); }
    printf("ds: %ldx%ld, %.2f s long, finished %ld after %.1f s\n", width, height, duration / 1e7, code, (GetTickCount() - start) / 1e3);
    return width == 320 && height == 240 && code == EC_COMPLETE ? 0 : 1;
}

int main(void)
{
    int argc, result; WCHAR **argv = CommandLineToArgvW(GetCommandLineW(), &argc), path[MAX_PATH];
    CoInitializeEx(NULL, COINIT_APARTMENTTHREADED); GetFullPathNameW(argv[2], MAX_PATH, path, NULL);
    result = argv[1][0] == 'm' ? media_foundation(path) : direct_show(path);
    fflush(stdout); ExitProcess(result);
}
