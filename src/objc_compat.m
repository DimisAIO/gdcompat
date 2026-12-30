// Stand-ins for objc4 entry points missing on iOS 10/12, plus three UIKit methods.
// Built WITHOUT ARC. Behaviour follows the objc_msgSend fallback paths in objc4
// (runtime/NSObject.mm).
#include <objc/runtime.h>
#include <objc/message.h>
#include <CoreGraphics/CGGeometry.h>

#define EXPORT __attribute__((visibility("default")))
#define S(n)   sel_registerName(n)

EXPORT Class objc_opt_class(id obj) {
    return ((Class (*)(id, SEL))objc_msgSend)(obj, S("class"));
}
EXPORT BOOL objc_opt_isKindOfClass(id obj, Class cls) {
    return ((BOOL (*)(id, SEL, Class))objc_msgSend)(obj, S("isKindOfClass:"), cls);
}
EXPORT BOOL objc_opt_respondsToSelector(id obj, SEL sel) {
    return ((BOOL (*)(id, SEL, SEL))objc_msgSend)(obj, S("respondsToSelector:"), sel);
}
EXPORT id objc_opt_new(Class cls) {
    return ((id (*)(Class, SEL))objc_msgSend)(cls, S("new"));
}
EXPORT id objc_alloc_init(Class cls) {          // missing before iOS 12.2
    id o = ((id (*)(Class, SEL))objc_msgSend)(cls, S("alloc"));
    return ((id (*)(id, SEL))objc_msgSend)(o, S("init"));
}

// --- UIKit methods the game calls without checking the iOS version ---
static long gd_maxFPS(id self, SEL _cmd) { return 60; }            // iOS < 10.3

static void gd_showMenu(id self, SEL _cmd, id view, CGRect rect) { // iOS < 13
    ((void (*)(id, SEL, CGRect, id))objc_msgSend)(self, S("setTargetRect:inView:"), rect, view);
    ((void (*)(id, SEL, BOOL, BOOL))objc_msgSend)(self, S("setMenuVisible:animated:"), YES, YES);
}
static void gd_hideMenu(id self, SEL _cmd) {                       // iOS < 13
    ((void (*)(id, SEL, BOOL, BOOL))objc_msgSend)(self, S("setMenuVisible:animated:"), NO, YES);
}

// class_addMethod never replaces an existing implementation, so newer iOS
// versions keep Apple's own methods.
__attribute__((constructor)) static void gd_backfill(void) {
    Class screen = objc_getClass("UIScreen");
    Class menu   = objc_getClass("UIMenuController");
    if (screen) class_addMethod(screen, S("maximumFramesPerSecond"), (IMP)gd_maxFPS, "q@:");
    if (menu) {
        class_addMethod(menu, S("showMenuFromView:rect:"), (IMP)gd_showMenu,
                        "v@:@{CGRect={CGPoint=dd}{CGSize=dd}}");
        class_addMethod(menu, S("hideMenu"), (IMP)gd_hideMenu, "v@:");
    }
}
