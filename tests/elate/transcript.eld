;;; transcript.eld --- conclusions-only org transcript -*- mode: emacs-lisp; -*-

;; Drives a real agent-shell session through the real submit entry point and
;; the real notification handler, with the scripted agent in mock-acp.py, and
;; asserts what the transcript filter in init-ai.el writes.  The ERT tests in
;; tests/emacs.d-test.el bind the session-update type by hand; here the type
;; reaches the filter only through `agent-shell--on-notification', so a wrong
;; binding or a mis-ordered advice fails these assertions.
;;
;; Asserted on the transcript after each turn:
;;  - thought and tool-call updates are never written to the org transcript;
;;  - user prompts and agent messages are, and a streamed message body is
;;    byte-for-byte what the agent sent (empty chunks, chunks starting with a
;;    newline, a heading split across chunks, the agent's own "## " heading);
;;  - a section heading never shares a line with text before it, including
;;    when the dropped entry was the separator and the file was left mid-line;
;;  - a markdown (.md) transcript is left unfiltered.

(:name "agent-shell transcript keeps conclusions only"
 :session (:ui "tty" :size "120x36" :config "init-file"
           :init_file "harness.el")
 :defaults (:timeout 40 :keys_delivery "events")
 :steps
 ((:comment "Wait for the sandboxed real init to finish.")
  (:wait "until" :pred "(and (boundp 'my-emacs-d) (featurep 'init-utils)
                            (featurep 'init-ai))"
         :timeout 120)

  (:comment "The scripted agent is a python3 program.")
  (:eval "(unless (executable-find \"python3\")
            (user-error \"python3 is needed for tests/elate/mock-acp.py\"))")

  (:comment "Start a real session with the scripted agent in a temp directory.")
  (:eval "(progn
            (require 'agent-shell)
            (require 'agent-shell-mock-agent)
            (setq agent-shell-mock-agent-acp-command
                  (list \"python3\"
                        (expand-file-name \"tests/elate/mock-acp.py\"
                                          my-elate-repo)))
            (setq my-elate-cwd (make-temp-file \"elate-transcript-\" t))
            (let ((default-directory my-elate-cwd))
              (agent-shell--dwim
               :config (agent-shell-mock-agent-make-agent-config)
               :new-shell t))
            t)")
  (:wait "idle")

  (:assert (:eval "(and (advice-member-p
                        'my/agent-shell-transcript-append-conclusions-only
                        'agent-shell--append-transcript)
                       (advice-member-p
                        'my/agent-shell--record-transcript-entry-type
                        'agent-shell--on-notification))"))

  (:comment "Locate the shell buffer and its org transcript path.")
  (:eval "(progn
            (setq my-elate-shell
                  (seq-find
                   (lambda (buffer)
                     (with-current-buffer buffer
                       (derived-mode-p 'agent-shell-mode)))
                   (buffer-list)))
            (setq my-elate-transcript
                  (buffer-local-value 'agent-shell--transcript-file
                                      my-elate-shell))
            (and my-elate-shell
                 (string-suffix-p \".org\" my-elate-transcript)))")
  (:wait "until" :pred "(with-current-buffer my-elate-shell
                          (and agent-shell--state
                               (map-nested-elt agent-shell--state
                                               '(:session :id))))"
         :timeout 30)

  (:comment "Helpers: submit via the real entry point, wait, and read the transcript.")
  (:eval "(defun my-elate-send (text)
            (with-current-buffer my-elate-shell
              (goto-char (point-max))
              (insert text)
              (call-interactively #'agent-shell-submit))
            t)")
  (:eval "(defun my-elate-idle-p ()
            (with-current-buffer my-elate-shell
              (not (shell-maker-busy))))")
  (:eval "(defun my-elate-transcript-text ()
            (with-temp-buffer
              (insert-file-contents my-elate-transcript)
              (buffer-string)))")
  (:eval "(defun my-elate-sections ()
            (let (sections kind lines)
              (dolist (line (split-string (my-elate-transcript-text) \"\\n\"))
                (if (string-prefix-p \"** \" line)
                    (let ((end (string-search \" (\" line 3)))
                      (when kind
                        (push (cons kind
                                    (mapconcat #'identity (nreverse lines) \"\\n\"))
                              sections))
                      (setq kind (and end (substring line 3 end))
                            lines nil))
                  (when kind (push line lines))))
              (when kind
                (push (cons kind
                            (mapconcat #'identity (nreverse lines) \"\\n\"))
                      sections))
              (nreverse sections)))")
  (:eval "(defun my-elate-glued-heading-p ()
            (let (glued)
              (dolist (line (split-string (my-elate-transcript-text) \"\\n\"))
                (unless (string-prefix-p \"** \" line)
                  (when (or (string-match-p (regexp-quote \"** User (\") line)
                            (string-match-p (regexp-quote \"** Agent (\") line))
                    (setq glued t))))
              glued))")

  (:comment "Turn 1: a thought, a tool call, then the answer.  Only the user prompt and the answer are written.")
  (:eval "(my-elate-send \"first prompt\")")
  (:wait "until" :pred "(and (my-elate-idle-p) (= (length (my-elate-sections)) 2))" :timeout 30)
  (:wait "idle")
  (:assert (:eval "(equal (mapcar #'car (my-elate-sections)) '(\"User\" \"Agent\"))"))
  (:assert (:eval "(let ((text (my-elate-transcript-text)))
                    (and (not (string-match-p (regexp-quote \"Thoughts\") text))
                         (not (string-match-p (regexp-quote \"Tool Call\") text))
                         (not (string-match-p (regexp-quote \"thinking A\") text))
                         (not (string-match-p (regexp-quote \"file-a\") text))
                         (string-match-p
                          (regexp-quote \"The answer, part one. Part two.\")
                          (cdr (car (last (my-elate-sections)))))))"))

  (:comment "Turn 2 ends cancelled after a message chunk with no trailing newline.  The turn-end separator is written.")
  (:eval "(my-elate-send \"second INTERRUPT\")")
  (:wait "until" :pred "(and (my-elate-idle-p) (= (length (my-elate-sections)) 4))" :timeout 30)
  (:wait "idle")
  (:assert (:eval "(equal (mapcar #'car (my-elate-sections))
                          '(\"User\" \"Agent\" \"User\" \"Agent\"))"))
  (:assert (:eval "(string-match-p (regexp-quote \"Interrupted mid-sentence\\n\\n\")
                                    (my-elate-transcript-text))"))

  (:comment "Turn 3 streams edge-case chunks and ends mid-line (the dropped tool update skips the separator).  The body must be what the agent sent.")
  (:eval "(my-elate-send \"third EDGE\")")
  (:wait "until" :pred "(and (my-elate-idle-p) (= (length (my-elate-sections)) 6))" :timeout 30)
  (:wait "idle")
  (:assert (:eval "(equal (mapcar #'car (my-elate-sections))
                          '(\"User\" \"Agent\" \"User\" \"Agent\" \"User\" \"Agent\"))"))
  (:assert (:eval "(let ((body (cdr (car (last (my-elate-sections))))))
                    (and (string-match-p
                          (regexp-quote \"Hello\\nworld\\n**** Heading split across chunks\\n**** Whole heading in one chunk\\nlast line\")
                          body)
                         (not (string-match-p (regexp-quote \"thinking\") body))
                         (not (string-match-p (regexp-quote \"Tool Call\") body))))"))

  (:comment "Turn 4 is the next prompt after the mid-line turn: its heading must start on its own line.")
  (:eval "(my-elate-send \"fourth prompt\")")
  (:wait "until" :pred "(and (my-elate-idle-p) (= (length (my-elate-sections)) 8))" :timeout 30)
  (:wait "idle")
  (:assert (:eval "(string-match-p (regexp-quote \"last line\\n** User (\")
                                    (my-elate-transcript-text))"))
  (:assert (:eval "(not (my-elate-glued-heading-p))"))
  (:assert (:eval "(let ((text (my-elate-transcript-text)))
                    (and (not (string-match-p (regexp-quote \"Thoughts\") text))
                         (not (string-match-p (regexp-quote \"Tool Call\") text))
                         (not (string-match-p (regexp-quote \"thinking\") text))
                         (not (string-match-p (regexp-quote \"file-a\") text))))"))

  (:comment "A markdown transcript is left unfiltered: thoughts and tool calls are still written.")
  (:eval "(progn
            (setq my-elate-md (expand-file-name \"markdown.md\" my-elate-cwd))
            (with-current-buffer my-elate-shell
              (setq-local agent-shell--transcript-file my-elate-md))
            t)")
  (:eval "(my-elate-send \"fifth prompt\")")
  (:wait "until" :pred "(and (file-exists-p my-elate-md)
                             (with-temp-buffer
                               (insert-file-contents my-elate-md)
                               (and (string-match-p
                                     (regexp-quote \"## Agent's Thoughts\")
                                     (buffer-string))
                                    (string-match-p
                                     (regexp-quote \"### Tool Call\")
                                     (buffer-string)))))"
         :timeout 30)
  (:wait "idle")
  (:assert (:eval "(let ((text (with-temp-buffer
                                 (insert-file-contents my-elate-md)
                                 (buffer-string))))
                    (and (string-match-p (regexp-quote \"## User (\") text)
                         (string-match-p (regexp-quote \"## Agent (\") text)
                         (string-match-p (regexp-quote \"fifth prompt\") text)))"))
  (:assert (:eval "(and (= (length (my-elate-sections)) 8)
                        (not (string-match-p (regexp-quote \"fifth prompt\")
                                             (my-elate-transcript-text))))"))))
