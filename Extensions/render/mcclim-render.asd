(in-package #:asdf-user)

(defsystem "mcclim-render"
  :description "Support for raster images McCLIM."
  :depends-on ("alexandria"
               "clim-core"
               "mcclim-fonts/truetype")
  :serial t
  :components ((:file "package")
               (:file "types")
               (:file "utilities")
               (:file "image")
               (:module "render"
                :serial t
                :components ((:file "path")
                             (:file "stroke")
                             (:file "dash")
                             (:file "coverage")))
               (:file "vectors")
               (:module "backend"
                :serial t
                :components ((:file "mirror")
                             (:file "medium")
                             (:file "pixmap")
                             (:file "port")))))
