(list :clim-package (not (null (find-package "CLIM")))
      :clim-2 (not (null (member :clim-2 *features*)))
      :clim-system (multiple-value-list (sct:get-system-version "CLIM"))
      :genera-clim-system (multiple-value-list (sct:get-system-version "Genera-CLIM")))
