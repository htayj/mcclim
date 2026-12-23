(list
 (list :still-unchanged
       (guarded (run-rows '((:flow 0 10) (:still 1 5) (:flow 2 7))
                          '((:flow 0 10) (:still 1 5) (:flow 2 7)))))
 (list :still-after-insertion
       (guarded (run-rows '((:flow 0 10) (:still 1 5) (:flow 2 7))
                          '((:flow 0 10) (:flow 3 20) (:still 1 5) (:flow 2 7)))))
 (list :still-after-growth
       (guarded (run-rows '((:flow 0 10) (:still 1 5) (:flow 2 7))
                          '((:flow 0 25) (:still 1 5) (:flow 2 7)))))
 (list :still-changed-after-growth
       (guarded (run-rows '((:flow 0 10) (:still 1 5) (:flow 2 7))
                          '((:flow 0 25) (:still 1 6) (:flow 2 7)))))
 (list :mover-after-growth
       (guarded (run-rows '((:flow 0 10) (:mover 1 5) (:flow 2 7))
                          '((:flow 0 25) (:mover 1 5) (:flow 2 7)))))
 (list :mover-changed-after-growth
       (guarded (run-rows '((:flow 0 10) (:mover 1 5) (:flow 2 7))
                          '((:flow 0 25) (:mover 1 6) (:flow 2 7))))))
