// THUG2 hooks for default.xbe. A strong definition replaces the recompiled function at that address, for example:
//
// #include "xdk/hle.h"
//
// X86_EXTERN_FUNC(__imp__sub_00012345);
// X86_FUNC(sub_00012345) {
//     __imp__sub_00012345(ctx, base);  // the original
// }
//
// [[hook]] entries in config/game.toml call the functions below (void name(X86Context&, uint8_t*)).
#include <cstdint>

#include "cpu/x86_context.h"

// [[hook]] after 00195728 (THUG2: 001E5718; or ecx, 0xF0000000) in Lock2DSurface: the title asked for the write combined view of the
// surface (lock flag 0x40). On the Switch that view at 0xF0000000 is not mapped (Horizon maps physical memory once),
// so the pointer is folded onto the same memory at 0x80000000 before it is stored in the D3DLOCKED_RECT. This is the
// only place in the XBE that makes such a pointer (GRAPHICSMODS.md, "write combined pointers").
void Thug2FoldWriteCombined(X86Context& ctx, uint8_t*) {
#ifdef __SWITCH__
    if (ctx.ecx >= 0xF0000000u) ctx.ecx -= 0x70000000u;
#else
    (void)ctx;
#endif
}

// THUG1 (USA): the game times each frame in its D3D swap callback (00173ED0), which the runtime does not call.
// Without it every frame counts as the shortest possible one, so below 60 fps the game runs in slow motion.
// [[hook]] entries after each call to Swap run the callback, giving it the current vertical blank count.
#include <cstring>

#include "cpu/x86_ops.h"

X86_EXTERN_FUNC(sub_00173ED0);

void Thug1SwapTiming(X86Context& ctx, uint8_t* base) {
    X86Context call = ctx;                        // the game's registers stay as they are
    const uint32_t info = ctx.esp - 64;           // D3DSWAPDATA, below the game's stack
    uint32_t data[5] = {};
    std::memcpy(&data[1], base + 0x35F0C8, 4);    // SwapVBlank: the counter the game's vblank callback advances
    std::memcpy(base + info, data, sizeof data);
    const uint32_t frame[2] = {0, info};          // return address, argument
    call.esp = info - 16;
    std::memcpy(base + call.esp, frame, sizeof frame);
    sub_00173ED0(call, base);
}

// THUG1 (USA): the save list is bubble sorted by date (00125307) until a pass swaps nothing. This comparison (esi and
// edi: the two saves, al = 1: swap them) also answers 1 when both dates are the same, so two such saves are swapped
// forever and the game hangs. If it wants the swap in both orders the dates are equal: the saves stay as they are.
X86_EXTERN_FUNC(__imp__sub_00122200);

X86_FUNC(sub_00122200) {
    X86Context other = ctx;
    other.esi = ctx.edi;
    other.edi = ctx.esi;
    __imp__sub_00122200(ctx, base);
    if (!(ctx.eax & 0xFFu)) return;
    __imp__sub_00122200(other, base);  // same stack: the return address is still in place, the rest is scratch
    if (other.eax & 0xFFu) ctx.eax &= ~0xFFu;
}
