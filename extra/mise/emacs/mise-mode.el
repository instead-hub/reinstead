;;; mise-mode.el --- Major mode for the mise DSL  -*- lexical-binding: t; -*-

;; Author: opencode
;; Keywords: languages
;; Package-Requires: ((emacs "25.1"))
;; Version: 0.1

;;; Commentary:

;; Font-lock support for mise, the DSL of extra/mise (mise.py).
;; It mirrors extra/mise/vim/syntax/mise.vim.  Install:
;;
;;   (add-to-list 'load-path "/path/to/rein/extra/mise/emacs")
;;   (require 'mise-mode)
;;
;; or with use-package:
;;
;;   (use-package mise-mode
;;     :load-path "/path/to/rein/extra/mise/emacs")

;;; Code:

(require 'font-lock)

(defgroup mise nil
  "Major mode for the mise DSL."
  :group 'languages)

(defun mise--words (words)
  "A symbol-bounded regexp for WORDS, without capturing groups."
  (concat "\\_<\\(?:" (mapconcat #'regexp-quote words "\\|") "\\)\\_>"))

(defconst mise--declarations
  (mise--words '("obj" "room" "door" "story" "ending" "class"
                 "mixin" "verb" "talk" "impl" "props" "refs"
                 "const" "global" "event" "type" "extend" "remove" "fn" "lua"
                 "entry" "extern"))
  "The section declarations of the mise language.")

(defconst mise--logic
  (mise--words '("if" "elseif" "else" "while" "match" "when" "default" "for" "local"
                 "return" "break" "stop" "pass" "method"))
  "The keywords of the mise logic blocks.")

(defconst mise--special
  (mise--words '("words" "word" "attrs" "attr" "dict" "disabled" "with"
                 "inside" "text" "found_in" "exit" "enter" "scope" "nam"
                 "tag" "way" "lifes"))
  "The mise field keys with a meaning of their own.")

(defconst mise--phases
  (mise--words '("on" "life" "before" "after" "post"))
  "The phases of the mise event handlers.")

(defconst mise--types
  (mise--words '("obj" "str" "num" "bool" "any" "event" "tbl" "list" "ref"
                 "fn"))
  "The value types of the mise language.")

(defconst mise--directives
  (mise--words '("game" "name" "version" "author" "info" "lang" "fmt"
                 "include" "require" "UUID"))
  "The top-level directives of a mise file.")

(defconst mise--operators (mise--words '("and" "or" "not" "in"))
  "The logic operators shared by mise and Lua.")

(defconst mise--mise-operators (mise--words '("of"))
  "The logic operators of the mise language alone.")

(defconst mise--constants (mise--words '("true" "false" "nil"))
  "The literals of the mise language.")

(defconst mise--todos (mise--words '("TODO" "FIXME" "XXX"))
  "The markers of things to do.")

(defconst mise--name "[[:word:]_]+"
  "The regexp of a mise identifier.")

(defconst mise--lua-keywords
  (mise--words '("break" "do" "else" "elseif" "end" "for" "function" "goto"
                 "if" "local" "repeat" "return" "then" "until" "while"))
  "The Lua keywords highlighted inside a lua block.")

(defun mise--code-p (pos)
  "Return non-nil when POS is in code rather than in a string or a comment."
  (save-match-data
    (save-excursion
      (let ((state (syntax-ppss pos)))
        (and (not (nth 3 state))
             (not (nth 4 state)))))))

(defun mise--make-matcher (regexp &optional mode)
  "Return a font-lock matcher for REGEXP.
MODE is `mise' for code outside lua blocks, `lua' for code inside
lua blocks, or `any' for code in either of them."
  (let ((re regexp))
    (lambda (limit)
      (let (found)
        (while (and (not found) (re-search-forward re limit t))
          (let* ((pos (match-beginning 0))
                 (lua (get-text-property pos 'mise-lua))
                 (code (mise--code-p pos)))
            (setq found
                  (and code
                       (cond ((eq mode 'mise) (not lua))
                             ((eq mode 'lua) lua)
                             (t t))))))
        found))))

(defun mise--lua-keyword-matcher (limit)
  "Match a Lua keyword inside a lua block up to LIMIT."
  (let (found)
    (while (and (not found)
                (re-search-forward mise--lua-keywords limit t))
      (let ((pos (match-beginning 0)))
        (setq found (and (get-text-property pos 'mise-lua)
                         (mise--code-p pos)))))
    found))

(defun mise--tag-matcher (limit)
  "Match a mise #tag in code outside lua blocks up to LIMIT."
  (let (found)
    (while (and (not found)
                (re-search-forward "#@?[[:alpha:]_][[:word:]_]*" limit t))
      (let ((pos (match-beginning 0)))
        (setq found (and (not (get-text-property pos 'mise-lua))
                         (mise--code-p pos)))))
    found))

(defun mise--patterns-field-p (pos)
  "Return non-nil when POS is inside a string value of a `patterns` field."
  (save-match-data
    (save-excursion
      (let ((ppss (syntax-ppss pos)))
        (let ((open (and (> (nth 0 ppss) 0) (nth 1 ppss)))
              (beg (nth 8 ppss)))
          (if (and open (eq (char-after open) ?\[))
              (progn
                (goto-char open)
                (string-match-p "\\`[ \t]*patterns[ \t]*=[ \t]*\\'"
                                (buffer-substring-no-properties
                                 (line-beginning-position) (point))))
            (when beg
              (goto-char beg)
              (string-match-p "\\`[ \t]*patterns[ \t]*=[ \t]*\\'"
                              (buffer-substring-no-properties
                               (line-beginning-position) (point))))))))))

(defun mise--in-verb-pattern-p (pos)
  "Return non-nil when POS is inside a quoted verb pattern string."
  (save-match-data
    (and (not (get-text-property pos 'mise-lua))
         (mise--patterns-field-p pos)
         (save-excursion
           (let ((ppss (syntax-ppss pos)))
             (and (nth 3 ppss)
                  (let ((beg (nth 8 ppss)))
                    (and (memq (char-after beg) '(?\" ?\'))
                         (progn
                           (goto-char beg)
                           (let ((end (ignore-errors (scan-sexps beg 1))))
                             (and end
                                  (string-match-p
                                   (concat ":[ \t]*" mise--name
                                           "[ \t]*\\(?:reverse\\)?[ \t]*\\'")
                                   (buffer-substring-no-properties
                                    (1+ beg) (1- end))))))))))))))

(defun mise--pattern-slot-matcher (limit)
  "Match a \"{slot}\" inside a verb pattern string up to LIMIT."
  (let (found)
    (while (and (not found)
                (re-search-forward (concat "{" mise--name "}") limit t))
      (setq found (mise--in-verb-pattern-p (match-beginning 0))))
    found))

(defun mise--pattern-event-matcher (limit)
  "Match the event name after \":\" in a verb pattern string up to LIMIT."
  (let (found)
    (while (and (not found)
                (re-search-forward
                 (concat ":[ \t]*\\(" mise--name "\\)"
                         "[ \t]*\\(?:reverse\\)?[ \t]*[\"']")
                 limit t))
      (setq found (mise--in-verb-pattern-p (match-beginning 0))))
    found))

(defvar mise-font-lock-keywords
  `(;; the section declarations of the line start
    (,(mise--make-matcher
       (concat "^[ \t]*\\(" mise--declarations "\\)\\(?:[ \t]\\|$\\)")
       'mise)
     (1 font-lock-keyword-face))
    ;; the top-level directives
    (,(mise--make-matcher (concat "^\\(" mise--directives "\\)") 'mise)
     (1 font-lock-preprocessor-face))
    ;; the logic keywords and the Lua keywords inside lua blocks
    (,(mise--make-matcher mise--logic 'mise)
     (0 font-lock-keyword-face))
    (mise--lua-keyword-matcher (0 font-lock-keyword-face))
    ;; the special field keys
    (,(mise--make-matcher
       (concat "^[ \t]*\\(" mise--special "\\)[ \t]*[:(=]") 'mise)
     (1 font-lock-type-face))
    ;; the phases
    (,(mise--make-matcher
       (concat "^[ \t]*\\(" mise--phases
               "\\)\\(?:[ \t]*\\(?:([^)\n]*)\\)?[ \t]*=[ \t]*\\|[ \t]+"
               mise--name "\\)")
       'mise)
     (1 font-lock-keyword-face))
    ;; the event names of a phase, the whole comma list at once
    (,(mise--make-matcher
       (concat "^[ \t]*" mise--phases "[ \t]+"
               "\\(" mise--name "\\(?:[ \t]*,[ \t]*" mise--name "\\)*\\)")
       'mise)
     (1 font-lock-function-name-face))
    ;; the names of events, implementations and "&name" references
    (,(mise--make-matcher
       (concat "^[ \t]*\\(?:extend[ \t]+\\)?event[ \t]+"
               "\\(" mise--name "\\(?:[ \t]*,[ \t]*" mise--name "\\)*\\)")
       'mise)
     (1 font-lock-function-name-face))
    (,(mise--make-matcher
       (concat "^[ \t]*impl[ \t]+\\([^ \t:\n]+\\)") 'mise)
     (1 font-lock-function-name-face))
    (,(mise--make-matcher
       (concat "^[ \t]*extend[ \t]+\\(type\\|event\\|verb\\)\\_>") 'mise)
     (1 font-lock-keyword-face))
    (,(mise--make-matcher
       (concat "^[ \t]*remove[ \t]+\\(verb\\)\\_>") 'mise)
     (1 font-lock-keyword-face))
    (,(mise--make-matcher
       (concat "^[ \t]*extern[ \t]+\\(fn\\|value\\|lvalue\\)\\_>") 'mise)
     (1 font-lock-keyword-face))
    (,(mise--make-matcher
       (concat "=[ \t]*method[ \t]+\\(" mise--name "\\)") 'mise)
     (1 font-lock-function-name-face))
    ;; a function value "&name"
    (,(mise--make-matcher (concat "&" mise--name) 'mise)
     (0 font-lock-function-name-face))
    ;; a type after ":" "," "|" "->", in fn(...) and in tbl[...] / ref[...]
    (,(mise--make-matcher
       (concat "\\(?::\\|,\\||\\|->\\)[ \t]*\\(" mise--types "\\)") 'mise)
     (1 font-lock-type-face))
    (,(mise--make-matcher
       (concat "\\_<fn[ \t]*([ \t]*\\(" mise--types "\\)") 'mise)
     (1 font-lock-type-face))
    (,(mise--make-matcher
       (concat "\\_<\\(?:tbl\\|ref\\)[ \t]*\\[[ \t]*\\(" mise--types "\\)")
       'mise)
     (1 font-lock-type-face))
    ;; the arrows, assignment/concat operators and the block markers
    (,(mise--make-matcher
       "\\(?:==\\|!=\\|~=\\|<=\\|>=\\|\\.\\.\\)" 'any)
     (0 font-lock-builtin-face))
    (,(mise--make-matcher "\\(?:->\\|:=\\|+=\\|-=\\)" 'mise)
     (0 font-lock-builtin-face))
    (,(mise--make-matcher "|\\(?:lua\\)?[ \t]*$" 'mise)
     (0 font-lock-builtin-face))
    (,(mise--make-matcher mise--operators 'any)
     (0 font-lock-builtin-face))
    (,(mise--make-matcher mise--mise-operators 'mise)
     (0 font-lock-builtin-face))
    ;; the references and the literals
    (mise--tag-matcher (0 font-lock-constant-face))
    (,(mise--make-matcher mise--constants 'any)
     (0 font-lock-constant-face))
    (,(mise--make-matcher
       "\\(?:^\\|[^[:alnum:]_]\\)\\([-+]?[0-9]+\\(?:\\.[0-9]+\\)?\\)\\_>"
       'any)
     (1 font-lock-constant-face))
    (,mise--todos . font-lock-warning-face)
    ;; a verb pattern: a "{slot}" and the event name after ":"
    (mise--pattern-slot-matcher (0 font-lock-builtin-face t))
    (mise--pattern-event-matcher (1 font-lock-function-name-face t))
    ;; a field key: at the line start, a word (or a comma list) and ":"/"("/"="
    (,(mise--make-matcher
       (concat "^[ \t]*\\(" mise--name
               "\\(?:[ \t]*,[ \t]*" mise--name "\\)*\\)[ \t]*[:(=]")
       'mise)
     (1 font-lock-variable-name-face)))
  "Font-lock expressions of `mise-mode'.")

(defvar mise-mode-syntax-table
  (let ((st (make-syntax-table prog-mode-syntax-table)))
    (modify-syntax-entry ?\" "\"" st)
    (modify-syntax-entry ?\' "\"" st)
    (modify-syntax-entry ?` "\"" st)
    (modify-syntax-entry ?\\ "\\" st)
    (modify-syntax-entry ?\n ">" st)
    (modify-syntax-entry ?# "." st)
    st)
  "Syntax table of `mise-mode'.")

(defun mise--propertize-lua-blocks (start end)
  "Mark the bodies of lua blocks in START..END with `mise-lua'."
  (save-excursion
    (goto-char (point-min))
    (while (and (< (point) end)
                (re-search-forward "^[ \t]*lua[ \t]*\\(?:#.*\\|--.*\\)?$" end t))
      (let* ((base (current-indentation))
             (block-start (line-beginning-position 2))
             (block-end
              (save-excursion
                (goto-char block-start)
                (while (and (< (point) (point-max))
                            (or (looking-at "[ \t]*$")
                                (> (current-indentation) base)))
                  (forward-line 1))
                (line-beginning-position)))
             (from (max start block-start))
             (to (min end block-end)))
        (when (< from to)
          (put-text-property from to 'mise-lua t))
        (goto-char (max (point) block-end))))))

(defun mise--line-start-p (pos)
  "Return non-nil when only spaces and tabs precede POS on its line."
  (save-excursion
    (goto-char pos)
    (let ((bol (line-beginning-position)))
      (skip-chars-backward " \t" bol)
      (= (point) bol))))

(defun mise-syntax-propertize (start end)
  "Mark the comments and the long strings of mise between START and END.

A comment is \"--\" (unless followed by a double quote outside a
lua block) or a \"#\" that does not start a tag; a \"#\" at the
start of a line outside parentheses is always a comment.  A long
string is [=[...]=] with any number of equal signs; a Lua long
comment --[=[...]=] spans lines."
  (save-excursion
    (remove-list-of-text-properties start end '(mise-lua))
    (mise--propertize-lua-blocks start end)
    (goto-char start)
    (let ((pos start)
          (state (parse-partial-sexp (point-min) start)))
      (while (< pos end)
        (goto-char pos)
        (if (not (re-search-forward "\\(?:\\[\\(=*\\)\\[\\|--\\|#\\)" end t))
            (setq pos end)
          (let ((mpos (match-beginning 0))
                (mend (match-end 0))
                (lua (get-text-property (match-beginning 0) 'mise-lua))
                (ch (char-after (match-beginning 0))))
            (setq state (parse-partial-sexp pos mpos nil nil state))
            (cond
              ((nth 3 state)
               (setq pos mend)
               (setq state (parse-partial-sexp mpos pos nil nil state)))
              ((nth 4 state)
               (goto-char mpos)
               (setq pos (line-end-position))
               (setq state (parse-partial-sexp mpos pos nil nil state)))
              ((eq ch ?\[)
               (let* ((close (concat "]" (match-string-no-properties 1) "]"))
                      (close-end
                       (save-excursion
                         (goto-char mend)
                         (when (search-forward close end t)
                           (match-end 0)))))
                 (if close-end
                     (progn
                       (put-text-property mpos (1+ mpos)
                                          'syntax-table (string-to-syntax "|"))
                       (put-text-property (1- close-end) close-end
                                          'syntax-table (string-to-syntax "|"))
                       (setq pos close-end)
                       (setq state (parse-partial-sexp mpos pos nil nil state)))
                   (setq pos (1+ mpos))
                   (setq state (parse-partial-sexp mpos pos nil nil state)))))
              ((eq ch ?-)
               (if (and (not lua)
                        (eq (char-after mend) ?\"))
                   ;; "--\"" is not a comment in mise code
                   (progn
                     (setq pos mend)
                     (setq state (parse-partial-sexp mpos pos nil nil state)))
                 (let* ((open (and lua
                                   (save-excursion
                                     (goto-char mend)
                                     (when (looking-at "\\[\\(=*\\)\\[")
                                       (list (match-end 0)
                                             (match-string-no-properties 1))))))
                        (close-end
                         (and open
                              (save-excursion
                                (goto-char (car open))
                                (when (search-forward
                                       (concat "]" (cadr open) "]") end t)
                                  (match-end 0))))))
                   (if close-end
                       (progn
                         (put-text-property mpos (1+ mpos)
                                            'syntax-table (string-to-syntax "<"))
                         (put-text-property (1- close-end) close-end
                                            'syntax-table (string-to-syntax ">"))
                         (save-excursion
                           (goto-char mpos)
                           (while (search-forward "\n" close-end t)
                             (put-text-property
                              (1- (point)) (point)
                              'syntax-table (string-to-syntax " "))))
                         (setq pos close-end)
                         (setq state
                               (parse-partial-sexp mpos pos nil nil state)))
                     (put-text-property mpos (1+ mpos)
                                        'syntax-table (string-to-syntax "<"))
                     (goto-char mpos)
                     (setq pos (line-end-position))
                     (setq state
                           (parse-partial-sexp mpos pos nil nil state))))))
              ((eq ch ?#)
               (cond
                 (lua
                  (setq pos mend)
                  (setq state (parse-partial-sexp mpos pos nil nil state)))
                 ((or (and (zerop (nth 0 state))
                           (mise--line-start-p mpos))
                      (not (progn (goto-char mend)
                                  (looking-at "@?[[:alpha:]_]"))))
                  (put-text-property mpos (1+ mpos)
                                     'syntax-table (string-to-syntax "<"))
                  (goto-char mpos)
                  (setq pos (line-end-position))
                  (setq state (parse-partial-sexp mpos pos nil nil state)))
                 (t
                  (setq pos mend)
                  (setq state (parse-partial-sexp mpos pos nil nil state)))))
              (t
               (setq pos mend)
               (setq state (parse-partial-sexp mpos pos nil nil state))))))))))

;;;###autoload
(define-derived-mode mise-mode prog-mode "mise"
  "Major mode for editing mise files.

The mise DSL is compiled by extra/mise/mise.py; see SPEC.md."
  :group 'mise
  :syntax-table mise-mode-syntax-table
  (setq-local font-lock-defaults '(mise-font-lock-keywords))
  (setq-local syntax-propertize-function #'mise-syntax-propertize)
  (setq-local parse-sexp-lookup-properties t)
  (setq-local comment-start "# ")
  (setq-local comment-end "")
  (setq-local comment-start-skip "\\(?:#+\\|--\\)[ \t]*")
  (setq-local comment-use-syntax t)
  (setq-local indent-tabs-mode nil)
  (setq-local tab-width 2)
  (setq-local indent-line-function #'tab-to-tab-stop))

;;;###autoload
(add-to-list 'auto-mode-alist '("\\.mise\\'" . mise-mode))

(provide 'mise-mode)

;;; mise-mode.el ends here
