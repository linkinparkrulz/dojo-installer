#! /usr/bin/env bash

if [ -n "${GUARD_SPLASH_INCLUDED:-}" ]; then
  return
fi

GUARD_SPLASH_INCLUDED=1

source "settings.sh"

# Display Dojo splash screen with logo (whiptail version)
function show_splash() {
  local splash_text="                                                                  
                                    ,;.                            
                                  ,ckOk,                           
                                .,xWMMMO:;                         
                                ckXMMMMMMWOl.                       
                            odxWNMMMWWNWMMMNWkdo.                   
                        .cX                   :ko.                 
                    .;lk;                     .'.  'Oo;.            
              Ok0XMW0o,;.                ..        'lOWMN0kO       
                  :MMMMMMMWNXXXXKKKKKKKKKXWNNXXNWWMMMMMMMo          
                          lKdMMMMMMMMMMMMMMMMMMMMd                  
                          l'kMMO   ;MMo   cMMM,o                   
                          ;,oMM:   .MM'   ,MMW.l                   
                          OxXMMWKKXNMMWKKXWMMM:d                   
                          ;MM',kc'ddxMlc'dl,;dlX                   
                                00d00KM0kdKOxkKOW                   
                                      :MMMMMO"

  whiptail --title "DOJO INSTALLER v$DOJO_VERSION" --msgbox "$splash_text" 25 80
}
