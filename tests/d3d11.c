// Draws a green triangle on a blue background with Direct3D 11, resizes the window and checks the pixels.
// Usage: d3d11.exe [seconds to keep the window open]
#define COBJMACROS
#define INITGUID
#include <windows.h>
#include <d3d11.h>
#include <d3dcompiler.h>
#include <stdio.h>
#include <stdlib.h>

static const char shader[] =
    "float4 vs(uint i : SV_VertexID) : SV_Position { return float4(i == 1 ? 0 : i ? 0.9 : -0.9, i == 1 ? 0.9 : -0.9, 0, 1); }"
    "float4 ps() : SV_Target { return float4(0, 1, 0, 1); }";
static ID3D11Device *device; static ID3D11DeviceContext *context; static IDXGISwapChain *chain;
static ID3D11VertexShader *vs; static ID3D11PixelShader *ps;

static void check(HRESULT hr, const char *what) { if (FAILED(hr)) { printf("%s: %08lx\n", what, hr); fflush(stdout); ExitProcess(1); } }
static void messages(void) { MSG m; while (PeekMessageW(&m, 0, 0, 0, PM_REMOVE)) DispatchMessageW(&m); }

static int frames(UINT width, UINT height, int count)
{
    const float blue[] = {0, 0, 1, 1}; D3D11_VIEWPORT viewport = {0, 0, width, height, 0, 1};
    D3D11_TEXTURE2D_DESC desc; D3D11_MAPPED_SUBRESOURCE map; ID3D11Texture2D *buffer, *copy; ID3D11RenderTargetView *view;
    BYTE corner[4], middle[4]; LARGE_INTEGER start, end, frequency;
    check(IDXGISwapChain_ResizeBuffers(chain, 2, width, height, DXGI_FORMAT_R8G8B8A8_UNORM, 0), "resize");
    QueryPerformanceFrequency(&frequency); QueryPerformanceCounter(&start);
    for (int i = 0; i < count; i++)
    {
        check(IDXGISwapChain_GetBuffer(chain, 0, &IID_ID3D11Texture2D, (void **)&buffer), "buffer");
        check(ID3D11Device_CreateRenderTargetView(device, (ID3D11Resource *)buffer, NULL, &view), "view");
        ID3D11DeviceContext_OMSetRenderTargets(context, 1, &view, NULL); ID3D11DeviceContext_RSSetViewports(context, 1, &viewport);
        ID3D11DeviceContext_ClearRenderTargetView(context, view, blue);
        ID3D11DeviceContext_IASetPrimitiveTopology(context, D3D11_PRIMITIVE_TOPOLOGY_TRIANGLELIST);
        ID3D11DeviceContext_VSSetShader(context, vs, NULL, 0); ID3D11DeviceContext_PSSetShader(context, ps, NULL, 0);
        ID3D11DeviceContext_Draw(context, 3, 0);
        if (i == count - 1)
        {
            ID3D11Texture2D_GetDesc(buffer, &desc); desc.Usage = D3D11_USAGE_STAGING; desc.BindFlags = 0; desc.CPUAccessFlags = D3D11_CPU_ACCESS_READ; desc.MiscFlags = 0;
            check(ID3D11Device_CreateTexture2D(device, &desc, NULL, &copy), "copy");
            ID3D11DeviceContext_CopyResource(context, (ID3D11Resource *)copy, (ID3D11Resource *)buffer);
            check(ID3D11DeviceContext_Map(context, (ID3D11Resource *)copy, 0, D3D11_MAP_READ, 0, &map), "map");
            memcpy(corner, (BYTE *)map.pData + 5 * map.RowPitch + 20, 4); memcpy(middle, (BYTE *)map.pData + height / 2 * map.RowPitch + width / 2 * 4, 4);
            ID3D11DeviceContext_Unmap(context, (ID3D11Resource *)copy, 0); ID3D11Texture2D_Release(copy);
        }
        ID3D11DeviceContext_OMSetRenderTargets(context, 0, NULL, NULL); ID3D11RenderTargetView_Release(view); ID3D11Texture2D_Release(buffer);
        check(IDXGISwapChain_Present(chain, 0, 0), "present"); messages();
    }
    QueryPerformanceCounter(&end);
    printf("%ux%u: %.0f frames/s, corner %d,%d,%d, middle %d,%d,%d\n", width, height, count * (double)frequency.QuadPart / (end.QuadPart - start.QuadPart),
           corner[0], corner[1], corner[2], middle[0], middle[1], middle[2]);
    return corner[2] == 255 && !corner[1] && middle[1] == 255 && !middle[2];
}

int main(int argc, char **argv)
{
    WNDCLASSW class = {.lpfnWndProc = DefWindowProcW, .lpszClassName = L"d3d11", .hCursor = LoadCursorW(0, (WCHAR *)IDC_ARROW)};
    DXGI_SWAP_CHAIN_DESC desc = {.BufferDesc = {640, 480, {60, 1}, DXGI_FORMAT_R8G8B8A8_UNORM}, .SampleDesc = {1}, .BufferUsage = DXGI_USAGE_RENDER_TARGET_OUTPUT,
                                 .BufferCount = 2, .Windowed = TRUE, .SwapEffect = DXGI_SWAP_EFFECT_FLIP_DISCARD};
    DXGI_ADAPTER_DESC adapter_desc; IDXGIDevice *dxgi; IDXGIAdapter *adapter; ID3DBlob *code, *error; D3D_FEATURE_LEVEL level; int ok; RECT r = {0, 0, 640, 480};
    RegisterClassW(&class); AdjustWindowRect(&r, WS_OVERLAPPEDWINDOW, FALSE);
    desc.OutputWindow = CreateWindowW(L"d3d11", L"Direct3D 11", WS_OVERLAPPEDWINDOW | WS_VISIBLE, 100, 100, r.right - r.left, r.bottom - r.top, 0, 0, 0, 0);
    check(D3D11CreateDeviceAndSwapChain(NULL, D3D_DRIVER_TYPE_HARDWARE, NULL, 0, NULL, 0, D3D11_SDK_VERSION, &desc, &chain, &device, &level, &context), "device");
    ID3D11Device_QueryInterface(device, &IID_IDXGIDevice, (void **)&dxgi); IDXGIDevice_GetAdapter(dxgi, &adapter); IDXGIAdapter_GetDesc(adapter, &adapter_desc);
    printf("%d-bit, %ls, feature level %x\n", (int)sizeof(void *) * 8, adapter_desc.Description, level);
    check(D3DCompile(shader, sizeof(shader) - 1, NULL, NULL, NULL, "vs", "vs_4_0", 0, 0, &code, &error), "vs"); check(ID3D11Device_CreateVertexShader(device, ID3D10Blob_GetBufferPointer(code), ID3D10Blob_GetBufferSize(code), NULL, &vs), "vs");
    check(D3DCompile(shader, sizeof(shader) - 1, NULL, NULL, NULL, "ps", "ps_4_0", 0, 0, &code, &error), "ps"); check(ID3D11Device_CreatePixelShader(device, ID3D10Blob_GetBufferPointer(code), ID3D10Blob_GetBufferSize(code), NULL, &ps), "ps");
    ok = frames(640, 480, 300);
    AdjustWindowRect((r = (RECT){0, 0, 900, 600}, &r), WS_OVERLAPPEDWINDOW, FALSE); SetWindowPos(desc.OutputWindow, 0, 0, 0, r.right - r.left, r.bottom - r.top, SWP_NOMOVE); messages();
    ok &= frames(900, 600, 300);
    fflush(stdout);
    for (DWORD start = GetTickCount(), wait = argc > 1 ? atoi(argv[1]) * 1000 : 0; GetTickCount() - start < wait;) frames(900, 600, 60);
    printf(ok ? "PASS\n" : "FAIL\n"); fflush(stdout); ExitProcess(!ok);
}
