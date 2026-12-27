/* MathCalc 笔记本页面：多行 LaTeX 编辑（MathLive）+ 右下角 KaTeX 输出。 */
(function () {
  'use strict';

  var container = document.getElementById('notebook');
  var bridge = window.webkit && window.webkit.messageHandlers && window.webkit.messageHandlers.mathcalc;
  var outcomes = {};
  var focusedId = null;
  var focusedField = null;
  var syncTimer = null;

  if (typeof MathfieldElement !== 'undefined') {
    try {
      MathfieldElement.soundsDirectory = null;
      MathfieldElement.fontsDirectory = 'vendor/mathlive/fonts';
    } catch (error) { /* 忽略配置失败 */ }
  }

  // MARK: - 基础工具

  function post(message) {
    if (bridge) bridge.postMessage(message);
  }

  /// 行 id 统一成小写：JS 的 crypto.randomUUID() 是小写，Swift 的 UUID.uuidString 是大写，
  /// 不归一的话 Swift 回传的结果会匹配不到行（答案「时有时无」的根因）。
  function normId(id) {
    return String(id === null || id === undefined ? '' : id).toLowerCase();
  }

  function uuid() {
    if (window.crypto && typeof window.crypto.randomUUID === 'function') {
      return window.crypto.randomUUID();
    }
    var chars = '0123456789abcdef';
    var out = '';
    for (var i = 0; i < 36; i++) {
      if (i === 8 || i === 13 || i === 18 || i === 23) { out += '-'; continue; }
      if (i === 14) { out += '4'; continue; }
      if (i === 19) { out += chars[(Math.random() * 4 | 0) + 8]; continue; }
      out += chars[Math.random() * 16 | 0];
    }
    return out;
  }

  function rowFor(id) {
    return container.querySelector('.line[data-id="' + normId(id) + '"]');
  }

  function fieldsOf(row) {
    return Array.prototype.slice.call(row.querySelectorAll('math-field'));
  }

  function valueOf(row) {
    if (row.classList.contains('has-system')) {
      // 联立大括号：每条式子是一个独立输入框，保存时序列化成标准 LaTeX cases 环境
      var parts = fieldsOf(row).map(function (field) { return field.value || ''; });
      return '\\begin{cases} ' + parts.join(' \\\\ ') + ' \\end{cases}';
    }
    var fields = fieldsOf(row);
    var body;
    if (fields.length >= 2) {
      // meet 条件行：关键字不放进 MathLive，发回 Swift 时拼成 `左边 meet 右边`
      body = (fields[0].value || '') + ' meet ' + (fields[1].value || '');
    } else {
      body = fields[0] ? (fields[0].value || '') : '';
    }
    // let 关键字不放进 MathLive：它作为行首的红色等宽前缀显示，发回 Swift 时再拼上
    return row.classList.contains('is-let') ? ('let ' + body) : body;
  }

  /// 识别保存的联立大括号：`\begin{cases} 式子1 \\ 式子2 … \end{cases}`。
  /// 返回每条式子的内容（至少两条，保留尾部空行方便继续输入）；不是联立形式返回 null。
  function splitSystemLatex(latex) {
    var match = String(latex || '').trim().match(/^\\begin\s*\{cases\}([\s\S]*)\\end\s*\{cases\}$/);
    if (!match) return null;
    var rows = splitCasesBody(match[1]);
    while (rows.length < 2) rows.push('');
    return rows;
  }

  /// 按顶层 `\\`（不在括号 / 嵌套命令内）把 cases 内容拆成多行。
  function splitCasesBody(body) {
    var text = String(body || '');
    var rows = [];
    var current = '';
    var depth = 0;
    for (var i = 0; i < text.length; i++) {
      var c = text.charAt(i);
      if (c === '\\') {
        if (text.charAt(i + 1) === '\\' && depth === 0) {
          rows.push(current.trim());
          current = '';
          i++;
          continue;
        }
        current += c;
        if (i + 1 < text.length) {
          var next = text.charAt(i + 1);
          if (/[A-Za-z]/.test(next)) {
            var j = i + 1;
            while (j < text.length && /[A-Za-z]/.test(text.charAt(j))) j++;
            current += text.slice(i + 1, j);
            i = j - 1;
          } else {
            current += next;
            i++;
          }
        }
        continue;
      }
      if (c === '{' || c === '(' || c === '[') depth++;
      else if (c === '}' || c === ')' || c === ']') depth = Math.max(0, depth - 1);
      current += c;
    }
    rows.push(current.trim());
    return rows;
  }

  /// 把保存的 LaTeX 拆成「let 前缀 + 数学内容」；只认行首的 `let`。
  function splitLetPrefix(latex) {
    var text = String(latex || '');
    var match = text.match(/^\s*let(?:\s+|$)/);
    if (!match) return { isLet: false, body: text };
    return { isLet: true, body: text.slice(match[0].length) };
  }

  /// 去掉 MathLive 给括号加的 \left / \right，只用于判断 let 目标形态。
  function stripFenceCommands(text) {
    return String(text || '').replace(/\\(?:left|right)(?![A-Za-z])/g, '').trim();
  }

  /// 与 Swift 的 parseLetTarget 对齐的简化判断：变量名（x、x_1）或函数头（f(x)、f(x, y)）。
  function isValidLetTarget(raw) {
    var text = stripFenceCommands(raw);
    if (/^[A-Za-z](?:_[A-Za-z0-9]+)?$/.test(text)) return true;
    var match = text.match(/^([A-Za-z])\s*\(([^()]*)\)$/);
    if (!match) return false;
    var inner = match[2].trim();
    if (inner === '') return true;
    var params = inner.split(',');
    for (var i = 0; i < params.length; i++) {
      if (!/^[A-Za-z](?:_[A-Za-z0-9]+)?$/.test(params[i].trim())) return false;
    }
    return true;
  }

  /// 在 let 行的内容里找顶层关键字 meet（不在 LaTeX 命令 / 括号内），
  /// 且前面是合法 let 目标、后面不是关系符（与 Swift firstMeetSplit 同一套规则）。
  function splitMeetKeyword(body) {
    var text = String(body || '');
    var depth = 0;
    for (var i = 0; i < text.length; i++) {
      var c = text.charAt(i);
      if (c === '\\') {
        i++;
        if (i < text.length && /[A-Za-z]/.test(text.charAt(i))) {
          while (i + 1 < text.length && /[A-Za-z]/.test(text.charAt(i + 1))) i++;
        }
        continue;
      }
      if (c === '{' || c === '(' || c === '[') { depth++; continue; }
      if (c === '}' || c === ')' || c === ']') { depth--; continue; }
      if (depth === 0 && text.substr(i, 4) === 'meet') {
        var before = text.slice(0, i).replace(/\s+$/, '');
        var after = text.slice(i + 4).replace(/^\s+/, '');
        var first = after.charAt(0);
        var afterLooksLikeConstraint = after === '' || (first !== '=' && first !== ':' && first !== '<' && first !== '>');
        if (before.trim() !== '' && isValidLetTarget(before) && afterLooksLikeConstraint) {
          return { before: before, after: after };
        }
      }
    }
    return null;
  }

  function createMeetPrefix(row) {
    var meetPrefix = document.createElement('span');
    meetPrefix.className = 'meet-prefix';
    meetPrefix.textContent = 'meet';
    meetPrefix.title = 'meet 条件（点击取消）';
    meetPrefix.addEventListener('mousedown', function (event) {
      event.preventDefault(); // 不抢输入框焦点
    });
    meetPrefix.addEventListener('click', function () {
      deactivateMeet(row);
    });
    return meetPrefix;
  }

  /// 把 meet 条件行合并回单个输入框（去掉红色 meet 关键字），返回左边的输入框。
  function collapseMeet(row) {
    var fields = fieldsOf(row);
    if (fields.length < 2) return fields[0] || null;
    fields[0].value = (fields[0].value || '') + (fields[1].value || '');
    for (var i = 1; i < fields.length; i++) fields[i].remove();
    var keyword = row.querySelector('.meet-prefix');
    if (keyword) keyword.remove();
    row.classList.remove('has-meet');
    return fields[0];
  }

  function deactivateMeet(row) {
    if (!row.classList.contains('has-meet')) return;
    var mf = collapseMeet(row);
    scheduleSync(0);
    if (mf) {
      try { mf.focus(); mf.position = mf.lastOffset; } catch (error) { /* 忽略 */ }
    }
  }

  function deactivateLet(row) {
    if (!row.classList.contains('is-let')) return;
    row.classList.remove('is-let');
    var mf = collapseMeet(row) || row.querySelector('math-field');
    scheduleSync(0);
    if (mf) { try { mf.focus(); } catch (error) { /* 忽略 */ } }
  }

  /// 用户在 MathLive 行首敲出 let 时，把它提升为红色前缀，MathLive 里只留后面的数学内容。
  /// MathLive 输入时可能还没敲空格（value 直接以 `let` 开头），所以按前缀匹配。
  function promoteIfTypedLet(row, mf) {
    if (row.classList.contains('is-let')) return false;
    var value = mf.value || '';
    if (value.indexOf('let') !== 0) return false;
    var rest = value.slice(3).replace(/^\s+/, '');
    row.classList.add('is-let');
    mf.value = rest;
    return true;
  }

  /// 用户在 let 行里敲出 meet 关键字时，把输入框拆成「左 | 红色 meet | 右」，
  /// 光标落到右边的输入框，继续输入条件式。
  function promoteIfTypedMeet(row, mf) {
    if (!row.classList.contains('is-let')) return false;
    if (fieldsOf(row).length !== 1) return false;
    var split = splitMeetKeyword(mf.value || '');
    if (!split) return false;
    var inputWrap = row.querySelector('.line-input');
    mf.value = split.before;
    var rhsField = document.createElement('math-field');
    rhsField.className = 'math-input';
    rhsField.value = split.after;
    inputWrap.appendChild(createMeetPrefix(row));
    inputWrap.appendChild(rhsField);
    row.classList.add('has-meet');
    attachFieldEvents(row, rhsField);
    try {
      rhsField.focus();
      rhsField.position = 0;
    } catch (error) { /* 忽略 */ }
    return true;
  }

  // MARK: - 联立大括号（Shift+Enter 展开）

  function createLetPrefix(row) {
    var letPrefix = document.createElement('span');
    letPrefix.className = 'let-prefix';
    letPrefix.textContent = 'let';
    letPrefix.title = 'let 定义（点击取消）';
    letPrefix.addEventListener('mousedown', function (event) {
      event.preventDefault(); // 不抢输入框焦点
    });
    letPrefix.addEventListener('click', function () {
      deactivateLet(row);
    });
    return letPrefix;
  }

  function createSystemBrace() {
    var brace = document.createElement('div');
    brace.className = 'system-brace';
    brace.setAttribute('aria-hidden', 'true');
    var ns = 'http://www.w3.org/2000/svg';
    var svg = document.createElementNS(ns, 'svg');
    svg.setAttribute('viewBox', '0 0 10 100');
    svg.setAttribute('preserveAspectRatio', 'none');
    svg.setAttribute('focusable', 'false');
    var path = document.createElementNS(ns, 'path');
    path.setAttribute('d', 'M9 0 C4.5 0 5 5 5 12 L5 40 C5 47 3.5 50 0.8 50 C3.5 50 5 53 5 60 L5 88 C5 95 4.5 100 9 100');
    path.setAttribute('fill', 'none');
    path.setAttribute('stroke', 'currentColor');
    path.setAttribute('stroke-width', '1.5');
    path.setAttribute('stroke-linecap', 'round');
    path.setAttribute('vector-effect', 'non-scaling-stroke');
    svg.appendChild(path);
    brace.appendChild(svg);
    return brace;
  }

  function createSystemField(row, latex) {
    var mf = document.createElement('math-field');
    mf.className = 'math-input system-field';
    mf.value = latex || '';
    attachFieldEvents(row, mf);
    return mf;
  }

  function focusFieldIn(row, field) {
    if (!field) return;
    focusedField = field;
    setFocused(row.dataset.id);
    try { field.focus(); } catch (error) { /* 忽略 */ }
  }

  /// 普通行按 Shift+Enter：当前内容变成大括号里的第一条式子，下面添一条空式子，光标移过去。
  function convertToSystem(row) {
    var inputWrap = row.querySelector('.line-input');
    if (!inputWrap) return;
    var fields = fieldsOf(row);
    var keepValue = fields[0] ? (fields[0].value || '') : '';
    inputWrap.innerHTML = '';
    focusedField = null;
    row.classList.remove('is-let', 'has-meet');
    row.classList.add('has-system');
    inputWrap.appendChild(createSystemBrace());
    var stack = document.createElement('div');
    stack.className = 'system-fields';
    var first = createSystemField(row, keepValue);
    var second = createSystemField(row, '');
    stack.appendChild(first);
    stack.appendChild(second);
    inputWrap.appendChild(stack);
    var out = row.querySelector('.line-output');
    if (out) {
      out.innerHTML = '';
      out.className = 'line-output';
    }
    row.classList.remove('has-ai', 'ai-running', 'ai-failed');
    scheduleSync(0);
    focusFieldIn(row, second);
  }

  /// 联立块里按 Shift+Enter：在当前式子下方追加一条空式子，光标移过去。
  function addSystemField(row, afterField) {
    var stack = row.querySelector('.system-fields');
    if (!stack) return;
    var field = createSystemField(row, '');
    if (afterField && afterField.parentNode === stack) {
      stack.insertBefore(field, afterField.nextSibling);
    } else {
      stack.appendChild(field);
    }
    scheduleSync(0);
    focusFieldIn(row, field);
  }

  /// 把联立行收拢回普通输入行（保留 keepField 的内容）。
  function collapseSystem(row, keepField) {
    if (!row.classList.contains('has-system') || !keepField) return;
    var inputWrap = row.querySelector('.line-input');
    if (!inputWrap) return;
    keepField.remove();
    inputWrap.innerHTML = '';
    row.classList.remove('has-system');
    keepField.className = 'math-input';
    inputWrap.appendChild(createLetPrefix(row));
    inputWrap.appendChild(keepField);
    focusFieldIn(row, keepField);
    scheduleSync(0);
  }

  /// 联立块里删掉一条式子：多于两条只移除当前空式子；只剩两条时收拢回普通单行。
  function removeSystemField(row, field) {
    var fields = fieldsOf(row);
    var index = fields.indexOf(field);
    if (index < 0 || fields.length <= 1) return false;
    if (fields.length === 2) {
      var other = fields[0] === field ? fields[1] : fields[0];
      collapseSystem(row, other);
      return true;
    }
    field.remove();
    var rest = fieldsOf(row);
    var neighbor = rest[Math.max(0, Math.min(index, rest.length - 1))];
    scheduleSync(0);
    focusFieldIn(row, neighbor);
    return true;
  }

  /// 整行清空（× 或唯一行）：联立块收拢成普通空行。
  function clearSystemRow(row) {
    var fields = fieldsOf(row);
    if (!fields.length) return;
    fields[0].value = '';
    collapseSystem(row, fields[0]);
  }

  // MARK: - DOM 构建

  function createRowElement(id, latex) {
    var row = document.createElement('div');
    row.className = 'line';
    row.dataset.id = normId(id);

    var inputWrap = document.createElement('div');
    inputWrap.className = 'line-input';

    var systemRows = splitSystemLatex(latex);
    if (systemRows) {
      row.classList.add('has-system');
      inputWrap.appendChild(createSystemBrace());
      var stack = document.createElement('div');
      stack.className = 'system-fields';
      for (var i = 0; i < systemRows.length; i++) {
        stack.appendChild(createSystemField(row, systemRows[i]));
      }
      inputWrap.appendChild(stack);
    } else {
      var parsed = splitLetPrefix(latex);
      inputWrap.appendChild(createLetPrefix(row));

      var mf = document.createElement('math-field');
      mf.className = 'math-input';
      inputWrap.appendChild(mf);
      if (parsed.isLet) row.classList.add('is-let');

      // let 行里带 meet 条件：拆成左右两个输入框，中间是红色等宽关键字
      var meetSplit = parsed.isLet ? splitMeetKeyword(parsed.body) : null;
      if (meetSplit) {
        mf.value = meetSplit.before;
        var rhsField = document.createElement('math-field');
        rhsField.className = 'math-input';
        rhsField.value = meetSplit.after;
        inputWrap.appendChild(createMeetPrefix(row));
        inputWrap.appendChild(rhsField);
        row.classList.add('has-meet');
        attachFieldEvents(row, mf);
        attachFieldEvents(row, rhsField);
      } else {
        mf.value = parsed.body;
        attachFieldEvents(row, mf);
      }
    }

    var output = document.createElement('div');
    output.className = 'line-output';

    var del = document.createElement('button');
    del.className = 'delete-btn';
    del.type = 'button';
    del.title = '删除这一行';
    del.setAttribute('aria-label', '删除这一行');
    del.textContent = '×';
    del.addEventListener('mousedown', function (event) {
      event.preventDefault(); // 不抢输入框焦点
    });
    del.addEventListener('click', function () {
      deleteRow(row);
    });

    row.appendChild(inputWrap);
    row.appendChild(output);
    row.appendChild(del);

    return row;
  }

  function attachFieldEvents(row, mf) {
    mf.addEventListener('input', function () {
      // 联立块里每条式子都是普通数学内容，不做 let / meet 关键字拆分
      if (!row.classList.contains('has-system')) {
        if (!promoteIfTypedLet(row, mf)) promoteIfTypedMeet(row, mf);
      }
      scheduleSync(70);
    });

    mf.addEventListener('focus', function () {
      focusedField = mf;
      setFocused(row.dataset.id);
      post({ type: 'focus', id: row.dataset.id });
    });

    mf.addEventListener('keydown', function (event) {
      handleKeyDown(event, row, mf);
    }, true);
  }

  // MARK: - 同步与渲染

  function scheduleSync(delay) {
    if (syncTimer) clearTimeout(syncTimer);
    if (!delay) {
      syncTimer = null;
      postSync();
      return;
    }
    syncTimer = setTimeout(function () {
      syncTimer = null;
      postSync();
    }, delay);
  }

  function postSync() {
    var lines = Array.prototype.map.call(container.querySelectorAll('.line'), function (row) {
      return { id: row.dataset.id, latex: valueOf(row) };
    });
    post({ type: 'sync', lines: lines });
  }

  function setFocused(id) {
    focusedId = normId(id);
    Array.prototype.forEach.call(container.querySelectorAll('.line'), function (row) {
      row.classList.toggle('focused', row.dataset.id === focusedId);
    });
  }

  function focusLine(id) {
    var row = rowFor(id);
    if (!row) return;
    var fields = fieldsOf(row);
    var mf = (focusedField && fields.indexOf(focusedField) >= 0) ? focusedField : fields[0];
    if (!mf) return;
    setFocused(id);
    focusedField = mf;
    try { mf.focus(); } catch (error) { /* 忽略 */ }
  }

  function renderLatexInto(element, latex) {
    try {
      katex.render(latex || '', element, { throwOnError: false, displayMode: false, strict: false });
    } catch (error) {
      element.textContent = latex || '';
      element.classList.add('plain-fallback');
    }
  }

  function renderOutput(out, row, item) {
    out.innerHTML = '';
    out.className = 'line-output';
    row.classList.remove('has-ai', 'ai-running', 'ai-failed');
    item = item || {};

    var aiStatus = item.aiStatus || 'idle';
    if (aiStatus === 'running') {
      row.classList.add('ai-running');
      var pending = document.createElement('div');
      pending.className = 'output-note ai-pending';
      var spinner = document.createElement('span');
      spinner.className = 'spinner';
      pending.appendChild(spinner);
      pending.appendChild(document.createTextNode('AI 计算中…'));
      out.appendChild(pending);
      return;
    }
    if (aiStatus === 'done') {
      row.classList.add('has-ai');
      if (item.aiAnswerLatex) {
        var aiAnswer = document.createElement('div');
        aiAnswer.className = 'output-answer ai-answer';
        renderLatexInto(aiAnswer, item.aiAnswerLatex);
        out.appendChild(aiAnswer);
      }
      if (item.kind === 'failure') {
        // let 定义行：AI 给了答案但无法绑定（多解 / 不是表达式）——同时显示原因
        var aiFailure = document.createElement('div');
        aiFailure.className = 'output-note error';
        aiFailure.textContent = item.message || 'AI 答案无法用于定义';
        out.appendChild(aiFailure);
      } else if (item.kind === 'undefined') {
        var aiMissing = document.createElement('div');
        aiMissing.className = 'output-note warn';
        aiMissing.textContent = (item.names || []).join('、') + ' 未定义，无法完成定义';
        out.appendChild(aiMissing);
      } else if (item.kind === 'unbound') {
        var aiUnbound = document.createElement('div');
        aiUnbound.className = 'output-note';
        aiUnbound.textContent = item.message || 'AI 答案未绑定为单一变量 / 函数';
        out.appendChild(aiUnbound);
      } else if (!item.aiAnswerLatex) {
        var note = document.createElement('div');
        note.className = 'output-note';
        note.textContent = '解答见右侧 AI 面板';
        out.appendChild(note);
      }
      return;
    }
    if (aiStatus === 'failed') {
      row.classList.add('ai-failed');
      var failed = document.createElement('div');
      failed.className = 'output-note error';
      failed.textContent = 'AI 请求失败，详见右侧';
      failed.title = item.aiError || '';
      out.appendChild(failed);
      return;
    }

    switch (item.kind) {
      case 'value':
        // 主答案（主题色）：有精确值就显示精确值（分数等），否则显示小数近似；
        // 次要一行（灰色小字）：有精确值时显示小数近似。
        var primary = item.exactLatex || item.approxLatex || item.latexAnswer || '';
        var secondary = item.exactLatex ? (item.approxLatex || item.latexAnswer || '') : '';
        var answer = document.createElement('div');
        answer.className = 'output-answer';
        renderLatexInto(answer, primary);
        out.appendChild(answer);
        if (secondary) {
          var approx = document.createElement('div');
          approx.className = 'output-approx';
          renderLatexInto(approx, secondary);
          out.appendChild(approx);
        }
        break;
      case 'symbolicValue':
        // 含已定义变量的代数式：主显示不代入的化简式（主题色），下方灰色小字是代入后的数值
        var symPrimary = item.latex || '';
        var symSecondary = item.exactLatex || item.approxLatex || '';
        var symAnswer = document.createElement('div');
        symAnswer.className = 'output-answer symbolic-answer';
        renderLatexInto(symAnswer, symPrimary);
        out.appendChild(symAnswer);
        if (symSecondary && symSecondary !== symPrimary) {
          var symValue = document.createElement('div');
          symValue.className = 'output-approx';
          renderLatexInto(symValue, symSecondary);
          out.appendChild(symValue);
        }
        break;
      case 'symbolic':
        // 含未定义变量的代数式：本地多项式化简结果，主题色显示
        var symbolic = document.createElement('div');
        symbolic.className = 'output-answer symbolic-answer';
        renderLatexInto(symbolic, item.latex || '');
        out.appendChild(symbolic);
        break;
      case 'needsAI':
        var hint = document.createElement('div');
        hint.className = 'output-note ai-hint';
        var wantsSimplify = (item.hint || '').indexOf('化简') >= 0;
        var wantsSystem = row.classList.contains('has-system') || (item.hint || '').indexOf('联立') >= 0;
        hint.textContent = row.classList.contains('is-let')
          ? '⌘↩ 交给 AI 完成定义'
          : (wantsSystem ? '⌘↩ 解联立式' : (wantsSimplify ? '⌘↩ 化简' : '⌘↩ 交给 AI'));
        hint.title = item.hint || '';
        hint.addEventListener('click', function () { requestAI(row); });
        out.appendChild(hint);
        break;
      case 'undefined':
        var names = (item.names || []).join('、');
        var missing = document.createElement('div');
        missing.className = 'output-note warn';
        missing.textContent = names + ' 未定义';
        missing.title = '先在上面定义 ' + names + '，或按 ⌘↩ 交给 AI';
        out.appendChild(missing);
        break;
      case 'failure':
        var failure = document.createElement('div');
        failure.className = 'output-note error';
        failure.textContent = item.message || '解析失败';
        out.appendChild(failure);
        break;
      case 'definition':
      case 'empty':
      default:
        break;
    }
  }

  function applyOutcomes(items) {
    if (!Array.isArray(items)) return;
    items.forEach(function (item) {
      if (!item || !item.id) return;
      var key = normId(item.id);
      item.id = key;
      outcomes[key] = item;
      var row = rowFor(key);
      if (!row) return;
      renderOutput(row.querySelector('.line-output'), row, item);
    });
  }

  // MARK: - 行操作与快捷键

  function insertLineAfter(row) {
    var id = uuid();
    var newRow = createRowElement(id, '');
    row.parentNode.insertBefore(newRow, row.nextSibling);
    scheduleSync(0);
    focusLine(id);
    newRow.scrollIntoView({ block: 'nearest' });
  }

  function deleteRow(row) {
    var rows = container.querySelectorAll('.line');
    if (focusedField && row.contains(focusedField)) focusedField = null;
    if (rows.length <= 1) {
      if (row.classList.contains('has-system')) {
        clearSystemRow(row);
      } else {
        var mf = row.querySelector('math-field');
        if (mf) mf.value = '';
      }
      scheduleSync(0);
      focusLine(row.dataset.id);
      return;
    }
    var prev = row.previousElementSibling;
    var next = row.nextElementSibling;
    row.remove();
    delete outcomes[row.dataset.id];
    scheduleSync(0);
    var target = prev || next;
    if (target) focusLine(target.dataset.id);
  }

  function requestAI(row) {
    if (!row) return;
    // 发 AI 前先把当前编辑内容立刻同步落盘（Enter / ⌘↩ 自动存储）
    scheduleSync(0);
    post({ type: 'execute', id: row.dataset.id, latex: valueOf(row) });
  }

  /// 函数面板 / 大型运算面板点击后：在当前聚焦行（或最后聚焦过的行）的光标处插入模板。
  /// 模板里的 `#?` 由 MathLive 变成可填写的占位框。
  function insertTemplate(template) {
    if (typeof template !== 'string' || template.length === 0) return;
    var rows = container.querySelectorAll('.line');
    if (rows.length === 0) return;
    var row = (focusedId && rowFor(focusedId)) || container.querySelector('.line.focused') || rows[rows.length - 1];
    if (!row) return;
    var fields = fieldsOf(row);
    var mf = (focusedField && fields.indexOf(focusedField) >= 0) ? focusedField : fields[0];
    if (!mf) return;
    focusLine(row.dataset.id);
    try {
      mf.executeCommand(['insert', template]);
    } catch (error) {
      try { mf.insert(template); } catch (fallbackError) { /* 忽略 */ }
    }
    try { mf.focus(); } catch (error) { /* 忽略 */ }
    scheduleSync(0);
  }

  function handleKeyDown(event, row, mf) {
    if (event.key === 'Enter') {
      if (event.metaKey) {
        event.preventDefault();
        event.stopImmediatePropagation();
        requestAI(row);
        return;
      }
      // Shift+Enter：展开 / 追加联立大括号（let / meet 定义行不参与，保持原语义）
      if (event.shiftKey && !event.altKey && !event.ctrlKey) {
        if (row.classList.contains('is-let')) return;
        event.preventDefault();
        event.stopImmediatePropagation();
        if (row.classList.contains('has-system')) {
          addSystemField(row, mf);
        } else {
          convertToSystem(row);
        }
        return;
      }
      if (!event.shiftKey && !event.altKey && !event.ctrlKey) {
        event.preventDefault();
        event.stopImmediatePropagation();
        insertLineAfter(row);
        return;
      }
    }
    if (event.key === 'Tab' && row.classList.contains('has-system') && !event.metaKey && !event.altKey && !event.ctrlKey) {
      var tabFields = fieldsOf(row);
      var tabIndex = tabFields.indexOf(mf);
      if (tabIndex >= 0) {
        var nextIndex = tabIndex + (event.shiftKey ? -1 : 1);
        if (nextIndex >= 0 && nextIndex < tabFields.length) {
          event.preventDefault();
          event.stopImmediatePropagation();
          focusFieldIn(row, tabFields[nextIndex]);
          return;
        }
      }
    }
    if (event.key === 'Backspace') {
      var fields = fieldsOf(row);
      var plain = !event.metaKey && !event.altKey && !event.ctrlKey;
      // 联立块里空式子按 Backspace：删掉这一条；只剩一条时收拢回普通行
      if (plain && row.classList.contains('has-system')) {
        if ((mf.value || '').trim() === '' && fields.length >= 2) {
          event.preventDefault();
          event.stopImmediatePropagation();
          removeSystemField(row, mf);
          return;
        }
      }
      // let 前缀在 MathLive 输入框之外：行首按 Backspace 先删掉红色 let 前缀，而不是卡住或直接删整行
      if (row.classList.contains('is-let') && plain && mf === fields[0]) {
        var atStart = false;
        try {
          atStart = mf.selectionIsCollapsed && mf.position === 0;
        } catch (error) { /* 忽略 */ }
        var body = (mf.value || '').trim();
        if (body === '' || atStart) {
          event.preventDefault();
          event.stopImmediatePropagation();
          deactivateLet(row);
          return;
        }
      }
      // meet 关键字在右边输入框之外：右边输入框行首按 Backspace 先删掉 meet 并把两边拼回去
      if (row.classList.contains('has-meet') && plain && fields.length >= 2 && mf === fields[1]) {
        var rhsAtStart = false;
        try {
          rhsAtStart = mf.selectionIsCollapsed && mf.position === 0;
        } catch (error) { /* 忽略 */ }
        if ((mf.value || '').trim() === '' || rhsAtStart) {
          event.preventDefault();
          event.stopImmediatePropagation();
          deactivateMeet(row);
          return;
        }
      }
      if ((mf.value || '').trim() === '' && fields.length === 1) {
        var rows = container.querySelectorAll('.line');
        if (rows.length > 1) {
          event.preventDefault();
          event.stopImmediatePropagation();
          deleteRow(row);
        }
      }
    }
  }

  // MARK: - 对外接口（Swift 调用）

  function setLines(lines, focusId) {
    container.innerHTML = '';
    outcomes = {};
    focusedField = null;
    if (!Array.isArray(lines) || lines.length === 0) {
      lines = [{ id: uuid(), latex: '' }];
    }
    lines = lines.map(function (line) {
      return { id: normId(line.id) || uuid(), latex: line.latex || '' };
    });
    lines.forEach(function (line, index) {
      var row = createRowElement(line.id, line.latex);
      var mf = row.querySelector('math-field');
      if (index === 0 && !line.latex) {
        mf.setAttribute('placeholder', '输入数学式子…');
      }
      container.appendChild(row);
    });
    postSync();
    focusLine(focusId || lines[0].id);
  }

  window.notebook = {
    setLines: setLines,
    applyOutcomes: applyOutcomes,
    focusLine: focusLine,
    insertTemplate: insertTemplate,
    version: 5
  };

  post({ type: 'ready' });
})();
