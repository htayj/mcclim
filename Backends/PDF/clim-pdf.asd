(in-package #:asdf-user)

(defsystem "clim-pdf/stream"
  :depends-on ("clim-core")
  :components ((:file "stream-macro")))

(defsystem "clim-pdf"
  :depends-on ("clim-pdf/stream"
               "cl-pdf"
               "cl-pdf-parser"
               "flexi-streams"
               "mcclim-fonts/truetype"
               "clim-postscript"
               "clim-postscript-font")
  :serial t
  :components ((:file "package")
               (:file "paper")
               (:file "class")
               (:file "fonts")
               (:file "graphics")
               (:file "sheet")
               (:file "output-destination"))
  :in-order-to ((test-op (test-op "clim-pdf/test"))))

(defsystem "clim-pdf/test"
  :depends-on ("clim-pdf"
               "fiveam"
               "mcclim/test-util")
  :components ((:module "test"
                :serial t
                :components ((:file "package")
                             (:file "smoke")
                             (:file "output-destination"))))
  :perform (test-op (operation component)
             (uiop:symbol-call '#:clim-pdf.test '#:run-tests)))
