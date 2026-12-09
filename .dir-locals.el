((lisp-mode . ((eval . (progn
                         (unless (featurep 'lisp0-mode)
                           (load (expand-file-name "tools/emacs/lisp0-mode"
                                                   (locate-dominating-file default-directory ".dir-locals.el"))
                                 nil t))
                         (lisp0-mode))))))
