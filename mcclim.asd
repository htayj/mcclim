;;;  (c) copyright 1998,1999,2000 by Michael McDonald (mikemac@mikemac.com)
;;;  (c) copyright 2000, 2014 by
;;;           Robert Strandh (robert.strandh@gmail.com)
;;;  (c) copyright 2005 by
;;;           Andreas Fuchs (asf@boinkor.net)
;;;
;;; This library is free software; you can redistribute it and/or
;;; modify it under the terms of the GNU Library General Public
;;; License as published by the Free Software Foundation; either
;;; version 2 of the License, or (at your option) any later version.
;;;
;;; This library is distributed in the hope that it will be useful,
;;; but WITHOUT ANY WARRANTY; without even the implied warranty of
;;; MERCHANTABILITY or FITNESS FOR A PARTICULAR PURPOSE.  See the GNU
;;; Library General Public License for more details.
;;;
;;; You should have received a copy of the GNU Library General Public
;;; License along with this library; if not, write to the
;;; Free Software Foundation, Inc., 59 Temple Place - Suite 330,
;;; Boston, MA  02111-1307  USA.

;;; The actual McCLIM system that people should to use in their ASDF
;;; package dependency lists.
(in-package #:asdf-user)

(defsystem "mcclim"
  :author ("Alessandro Serra"
           "Alexey Dejneka"
           "Andrea Demichele"
           "Andreas Fuchs"
           "Andy Hefner"
           "Arnaud Rouanet"
           "Brian Mastenbrook"
           "Brian Spilsbury"
           "Christophe Rhodes"
           "Clemens Fruhwirth"
           "Cyrus Harmon"
           "Daniel Barlow"
           "Daniel Kochmański"
           "Duncan Rose"
           "Edena Pixel"
           "Elias Mårtenson"
           "Frank Buss"
           "Gilbert Baumann"
           "Iban Hatchondo"
           "Julien Boninfan"
           "Jan Moringen"
           "Lionel Salabartan"
           "Max-Gerd Retzlaff"
           "Mike McDonald"
           "Nisar Ahmad"
           "Peter Mechleborg"
           "Rainer Joswig"
           "Robert Goldman"
           "Robert Strandh"
           "Rudi Schlatte"
           "Timothy Moore")
  :license "LGPL-2.1+"
  :version "1.0.0"
  :description "McCLIM is an implementation of the CLIM 2.0 specification."
  :long-description "McCLIM is an implementation of the CLIM 2.0 specification.

CLIM (Common Lisp Interface Manager) is an advanced graphical user
interface management system."
  :depends-on ("mcclim/looks" "mcclim/extensions")
  :components ((:file "Auxiliary/default-icons")
               (:file "Auxiliary/prepared-classes" :depends-on ("Auxiliary/default-icons"))
               (:file "Auxiliary/kept-dispatch" :depends-on ("Auxiliary/prepared-classes")))
  :in-order-to ((test-op (test-op "mcclim/test"))))

;;; A system that loads the appropriate backend for the current platform.
(defsystem "mcclim/looks"
  :depends-on ("clim-core"
               "mcclim-clx"                                          #| truetype clx backend |#
               (:feature :mcclim-ffi-freetype "mcclim-clx/freetype") #| adds freetype        |#
               "mcclim-clx-fb"                                       #| experimental backend |#
               ;; null backend
               "mcclim-null"))

(defsystem "mcclim/extensions"
  :depends-on ("mcclim-bitmaps"
               "conditional-commands"
               "mcclim-layouts/tab"
               "clim-pdf"
               "clim-postscript"
               "mcclim-franz"))

(defmethod perform :after ((op load-op) (c (eql (find-system :mcclim))))
  (pushnew :clim *features*)) ; The fact that CLIM itself is available is true when all is loaded.

(defsystem "mcclim/light"
  :depends-on ("clim-core" "clim-pdf/stream" "clim-postscript/stream")
  :components ((:file "Auxiliary/light-icons")
               (:file "Auxiliary/light-start")))

(defsystem "mcclim/light-clx"
  :description "CLX with TrueType fonts and default icons, without the output extensions."
  :depends-on ("mcclim-clx" "mcclim/light")
  :perform (load-op (op c) (uiop:symbol-call :clim-internals :finish-light-start)))

(defsystem "mcclim/light-sdl2"
  :description "SDL2 with TrueType fonts and default icons, without the output extensions."
  :depends-on ("mcclim-sdl2" "mcclim/light")
  :perform (load-op (op c) (uiop:symbol-call :clim-internals :finish-light-start)))

(defsystem "mcclim/prepare-image"
  :description "Exercise common CLIM operations before saving an image."
  :depends-on ("mcclim-null")
  :components ((:file "Auxiliary/prepare-image")))

(defsystem "mcclim/test"
  :depends-on ("mcclim"
               "mcclim-svg"
               "mcclim-raster-image"
               "fiveam"
               "mcclim/test-util")
  :components ((:module "Tests"
                :serial t
                :components ((:file "package")
                             (:file "utils")
                             (:file "input-editing")
                             (:file "commands")
                             (:file "text-selection")
                             (:file "degraft-toolkit")
                             (:file "frame-flush")
                             (:module "locks"
                              :serial t
                              :components ((:file "ports")
                                           (:file "queues")
                                           (:file "input")
                                           (:file "finish")
                                           (:file "finish-limits")
                                           (:file "finish-retry")
                                           (:file "deferred")
                                           (:file "output")
                                           (:file "window-options")))
                             (:file "text-formatting")
                             (:file "text-styles")
                             (:file "setf-star")
                             (:file "dynamic-vars")
                             (:file "classes")
                             (:file "kept-dispatch")
                             (:file "compiler")
                             (:module "geometry"
                              :depends-on ("package")
                              :serial t
                              :components ((:file "transforms")
                                           (:file "regions")
                                           (:file "bounding-rectangles")
                                           (:file "algebra")))
                             (:module "drawing"
                              :depends-on ("package")
                              :components ((:file "medium")
                                           (:file "design")))
                             (:module "extended-streams"
                              :depends-on ("package")
                              :components ((:file "stream-input")
                                           (:file "input-editing")
                                           (:file "gestures")
                                           (:file "recording")))
                             (:module "presentations"
                              :depends-on ("package")
                              :components ((:file "presentation-types")
                                           (:file "presentation-functions")
                                           (:file "presentation-inheritance")
                                           (:file "translators")
                                           (:file "standard-presentations")))
                             (:module "frames"
                              :depends-on ("package")
                              :components ((:file "define-application-frame")))
                             (:module "ledger"
                              :depends-on ("package")
                              :serial t
                              :components ((:file "support")
                                           (:file "stream-options")
                                           (:file "gadgets")
                                           (:file "commands")
                                           (:file "command-loop")
                                           (:file "menus")
                                           (:file "events")
                                           (:file "stream-pointer")
                                           (:file "repaint")
                                           (:file "grafts")
                                           (:file "bitmap-files")
                                           (:file "lambda-lists")
                                           (:file "item-lists")
                                           (:file "frame-panes")
                                           (:file "fonts")
                                           (:file "redisplay")
                                           (:file "output-records")
                                           (:file "compose")
                                           (:file "copy-area")
                                           (:file "documents")
                                           (:file "device-fonts")
                                           (:file "streams")
                                           (:file "dialogs")
                                           (:file "genera-arguments")
                                           (:file "geometry")
                                           (:file "drawing")
                                           (:file "windows")
                                           (:file "sheets")
                                           (:file "genera-names")
                                           (:file "progress-notes")
                                           (:file "activities")
                                           (:file "histories")
                                           (:file "palettes")
                                           (:file "motion-translators")
                                           (:file "input-cursor")
                                           (:file "franz-names")
                                           (:file "franz-button")
                                           (:file "franz-overlap")
                                           (:file "franz-dialog")
                                           (:file "franz-cases")
                                           (:file "franz-suite")
                                           (:file "timers")
                                           (:file "silica-names"))))))
  :perform (test-op (operation component)
             (uiop:symbol-call '#:clim-tests '#:run-tests)))

(defsystem "mcclim/test-manual"
  :depends-on ("mcclim"
               "mcclim-raster-image"
               "mcclim/prepare-image"
               "clim-examples"
               "clim-listener"
               "clim-debugger"
               "clouseau")
  :components ((:module "Tests"
                :components ((:file "manual")))))

(defsystem "mcclim/test-util"
  :depends-on ("mcclim"
               "fiveam")
  :components ((:module "Tests/util"
                :serial t
                :components ((:file "package")
                             (:file "processes")
                             (:file "bindings")
                             (:file "test-page")))))

(defsystem "mcclim/properties"
  :depends-on ("mcclim"
               "mcclim-raster-image"
               "mcclim-svg"
               "mcclim/test-util"
               "alexandria"
               "fiveam"
               "check-it")
  :components ((:module "Tests/properties"
                :serial t
                :components ((:file "package")
                             (:file "harness")
                             (:file "planted")
                             (:module "generators"
                              :serial t
                              :components ((:file "base")
                                           (:file "geometry")
                                           (:file "scene")))
                             (:module "support"
                              :serial t
                              :components ((:file "raster")
                                           (:file "self-test")))
                             (:module "geometry"
                              :serial t
                              :components ((:file "model")
                                           (:file "transforms")
                                           (:file "regions")
                                           (:file "curves")
                                           (:file "bounding-rectangles")
                                           (:file "planted")
                                           (:file "regressions")))
                             (:module "drawing"
                              :serial t
                              :components ((:file "oracle")
                                           (:file "shapes")
                                           (:file "options")
                                           (:file "designs")
                                           (:file "paths")
                                           (:file "record-designs")
                                           (:file "planted")
                                           (:file "regressions")
                                           (:file "device-fonts")))
                             (:module "records"
                              :serial t
                              :components ((:file "model")
                                           (:file "tree")
                                           (:file "replay")
                                           (:file "planted")
                                           (:file "regressions")))
                             (:module "render"
                              :serial t
                              :components ((:file "strokes")
                                           (:file "text")
                                           (:file "images")
                                           (:file "planted")
                                           (:file "regressions")))
                             (:module "redisplay"
                              :serial t
                              :components ((:file "documents")
                                           (:file "redisplay")
                                           (:file "layouts")
                                           (:file "own-records")
                                           (:file "planted")
                                           (:file "regressions")))
                             (:module "formatting"
                              :serial t
                              :components ((:file "text")
                                           (:file "tables")
                                           (:file "graphs")
                                           (:file "planted")
                                           (:file "regressions")))
                             (:module "presentations"
                              :serial t
                              :components ((:file "generators")
                                           (:file "lattice")
                                           (:file "round-trip")
                                           (:file "translators")
                                           (:file "planted")
                                           (:file "regressions")))
                             (:module "input"
                              :serial t
                              :components ((:file "buffer-model")
                                           (:file "editor")
                                           (:file "newlines")
                                           (:file "positions")
                                           (:file "cursor")
                                           (:file "gestures")
                                           (:file "queue-model")
                                           (:file "planted")
                                           (:file "regressions")))
                             (:module "commands"
                              :serial t
                              :components ((:file "generators")
                                           (:file "tables")
                                           (:file "parsing")
                                           (:file "planted")
                                           (:file "regressions")
                                           (:file "destinations")))
                             (:module "sheets"
                              :serial t
                              :components ((:file "test-port")
                                           (:file "model")
                                           (:file "ops")
                                           (:file "genealogy")
                                           (:file "events")
                                           (:file "tracking")
                                           (:file "planted")
                                           (:file "regressions")))
                             (:module "layout"
                              :serial t
                              :components ((:file "generators")
                                           (:file "space")
                                           (:file "panes")
                                           (:file "frames")
                                           (:file "setters")
                                           (:file "colors")
                                           (:file "gadgets")
                                           (:file "planted")
                                           (:file "regressions")))
                             (:module "robust"
                              :serial t
                              :components ((:file "port")
                                           (:file "frames")
                                           (:file "closing")
                                           (:file "scripts")
                                           (:file "planted")
                                           (:file "regressions")
                                           (:file "faults")
                                           (:file "fault-planted")
                                           (:file "fault-regressions")
                                           (:file "ended-ports")
                                           (:file "painted-windows")
                                           (:file "window-streams")
                                           (:file "growth")
                                           (:file "covered")
                                           (:file "text-editor")
                                           (:file "text-wrap")
                                           (:file "copies")
                                           (:file "kept-media")
                                           (:file "command-loop")
                                           (:file "threads")
                                           (:file "thread-planted")
                                           (:file "thread-regressions")
                                           (:file "dynamic-slots")
                                           (:file "lock-order")
                                           (:file "shown")
                                           (:file "thread-repaint")
                                           (:file "thread-copies")
                                           (:file "thread-kept-media")
                                           (:file "layouts")
                                           (:file "redefinition")
                                           (:file "dialogs")
                                           (:file "menus")
                                           (:file "processes")
                                           (:file "timers")
                                           (:file "typed-lines")
                                           (:file "keyboard")))
                             (:module "backend"
                              :serial t
                              :components ((:file "subjects")
                                           (:file "scripted")
                                           (:file "backends")
                                           (:file "port")
                                           (:file "graft")
                                           (:file "refusals")
                                           (:file "windows")
                                           (:file "text")
                                           (:file "pixels")
                                           (:file "copies")
                                           (:file "scenes")
                                           (:file "planted")
                                           (:file "regressions"))))))
  :perform (test-op (operation component)
             (uiop:symbol-call '#:clim-properties '#:run-properties)))

(defsystem "mcclim/robustness"
  :depends-on ("mcclim/properties"
               "clim-examples")
  :components ((:module "Tests/robustness"
                :serial t
                :components ((:file "package")
                             (:file "fuzz")
                             (:file "faults")
                             (:file "threads"))))
  :perform (test-op (operation component)
             (uiop:symbol-call '#:clim-robustness '#:run-robustness)))

;;; The fact that our CLIM implementation is McCLIM is already true now.
;;; This feature is notably used by ESA and DREI, in cases where they need to
;;; know whether they are compiled with McCLIM or another CLIM implementation.
(pushnew :mcclim *features*)
