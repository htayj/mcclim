(defsystem "mcclim-parity-genera"
  :description "Behaviour probes compared with stored results from CLIM 72 on Genera 8.5."
  :depends-on ("mcclim" "mcclim-null" "mcclim-raster-image" "fiveam")
  :serial t
  :components ((:module "fork"
                :serial t
                :components ((:file "adapter")
                             (:file "suite"))))
  :perform (test-op (operation component)
             (uiop:symbol-call "MCCLIM-PARITY-GENERA" "RUN-TESTS")))
