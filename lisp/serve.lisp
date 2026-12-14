;;;; SPDX-FileCopyrightText: 2026 Yiyu Zhou <yiyu@yiyuzhou.io>
;;;;
;;;; SPDX-License-Identifier: 0BSD OR CC0-1.0

;;;; Static file server on 127.0.0.1:8000 for the directory site/:
;;;;
;;;;   sbcl --script lisp/serve.lisp

(require :asdf)
(asdf:load-system :hunchentoot)

(defclass site-acceptor (hunchentoot:easy-acceptor) ()
  (:documentation "Acceptor that serves index.html for every directory."))

;;; Hunchentoot serves index.html only for /.  REQUEST-PATHNAME returns NIL
;;; for a path with .., which the default method then refuses.
(defmethod hunchentoot:acceptor-dispatch-request
    ((acceptor site-acceptor) request)
  (let ((path (hunchentoot:request-pathname request)))
    (if (and path (null (pathname-name path)))
        (hunchentoot:handle-static-file
         (merge-pathnames "index.html"
                          (merge-pathnames
                           path (hunchentoot:acceptor-document-root acceptor))))
        (call-next-method))))

(hunchentoot:start
 (make-instance 'site-acceptor
                :address "127.0.0.1"
                :port 8000
                :document-root (truename "site/")
                :access-log-destination nil))
(loop (sleep 3600))
