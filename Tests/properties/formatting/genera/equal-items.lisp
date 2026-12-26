(defun items (stream widths)
  (dolist (width widths)
    (clim:formatting-cell (stream) (box stream width 10))))

(list
 (probe default (0 0)
   (clim:formatting-item-list (s :x-spacing 6 :y-spacing 4 :n-columns 3)
     (items s '(10 20 30 10 20 15))))
 (probe equalized (0 0)
   (clim:formatting-item-list (s :x-spacing 6 :y-spacing 4 :n-columns 3
                                 :equalize-column-widths t)
     (items s '(10 20 30 10 20 15))))
 (probe not-equalized (0 0)
   (clim:formatting-item-list (s :x-spacing 6 :y-spacing 4 :n-columns 3
                                 :equalize-column-widths nil)
     (items s '(10 20 30 10 20 15))))
 (probe equalized-max-width (0 0)
   (clim:formatting-item-list (s :x-spacing 6 :y-spacing 4 :max-width 90
                                 :equalize-column-widths t)
     (items s '(10 20 30 10 20 15)))))
