update_input :: ()
{
    memcpy(*keysLastFrame, *keys, size_of(bool) * xx KEY_COUNT);
    memcpy(*buttonsLastFrame, *buttons, size_of(bool) * xx BUTTON_COUNT);
    mouseWheelDeltaX = 0;
    mouseWheelDeltaY = 0;
}

input_process_event :: (event: *SDL_Event)
{
    if event.type == .KEY_DOWN || event.type == .KEY_UP
    {
        keys[event.key.scancode] = (event.type == .KEY_DOWN);
    }
    else if event.type == .MOUSE_BUTTON_DOWN || event.type == .MOUSE_BUTTON_UP
    {
        buttons[event.button.button] = (event.type == .MOUSE_BUTTON_DOWN);
    }
    else if event.type == .MOUSE_WHEEL
    {
        mouseWheelDeltaX += xx event.wheel.x;
        mouseWheelDeltaY += xx event.wheel.y;
    }
}

key_is_pressed :: inline (scancode: SDL_Scancode) -> pressed: bool
{
    return keys[scancode];
}

key_is_pressed_this_frame :: inline (scancode: SDL_Scancode) -> pressed: bool
{
    return keys[scancode] && !keysLastFrame[scancode];
}

key_is_released_this_frame :: inline (scancode: SDL_Scancode) -> released: bool
{
    return !keys[scancode] && keysLastFrame[scancode];
}

#scope_file

KEY_COUNT        :: SDL_Scancode.COUNT;
BUTTON_COUNT     :: SDL_BUTTON_X1 + 1;
keys              : [KEY_COUNT]bool;
keysLastFrame     : [KEY_COUNT]bool;
buttons           : [BUTTON_COUNT]bool;
buttonsLastFrame  : [BUTTON_COUNT]bool;
mouseWheelDeltaX  : s32;
mouseWheelDeltaY  : s32;

#import "jai-sdl3";
