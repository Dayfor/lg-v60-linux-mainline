# Mapeo SDL2 para mandos Xbox Wireless por Bluetooth (sin sobrescribir entradas previas)
_V60_XBOX_MAP="050000005e040000e002000003090000,Xbox Wireless Controller,a:b0,b:b1,x:b2,y:b3,back:b6,guide:b8,start:b7,leftstick:b9,rightstick:b10,leftshoulder:b4,rightshoulder:b5,dpup:h0.1,dpdown:h0.4,dpleft:h0.8,dpright:h0.2,leftx:a0,lefty:a1,rightx:a3,righty:a4,lefttrigger:a2,righttrigger:a5,platform:Linux,"
if [ -n "${SDL_GAMECONTROLLERCONFIG:-}" ]; then
    export SDL_GAMECONTROLLERCONFIG="${SDL_GAMECONTROLLERCONFIG}
${_V60_XBOX_MAP}"
else
    export SDL_GAMECONTROLLERCONFIG="${_V60_XBOX_MAP}"
fi
unset _V60_XBOX_MAP
