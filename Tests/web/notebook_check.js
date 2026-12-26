(function () {
  var results = [];
  function check(name, cond, info) { results.push({ name: name, pass: !!cond, info: info === undefined ? '' : String(info) }); }
  var nb = window.notebook;
  if (!nb) { return JSON.stringify({ results: [{ name: 'window.notebook 存在', pass: false, info: '' }] }); }

  // Swift 的 UUID.uuidString 是大写，JS 的 randomUUID 是小写：两种大小写都要能匹配
  var id1 = 'a1b2c3d4-e5f6-4a7b-8c9d-0e1f2a3b4c5d';
  nb.setLines([{ id: id1.toUpperCase(), latex: '\\frac{1}{2}+\\sqrt{4}' }], id1.toUpperCase());
  var rows = document.querySelectorAll('.line');
  check('setLines 创建 1 行', rows.length === 1, rows.length);
  var mf = rows[0].querySelector('math-field');
  check('math-field 存在', !!mf);
  check('math-field 保留 LaTeX', mf && mf.value === '\\frac{1}{2}+\\sqrt{4}', mf && mf.value);
  check('首行标记为 focused', rows[0].classList.contains('focused'));

  check('DOM 行 id 归一成小写', rows[0].dataset.id === id1, rows[0].dataset.id);
  nb.applyOutcomes([{ id: id1.toUpperCase(), kind: 'value', approxLatex: '2.5', exactLatex: '\\frac{5}{2}', aiStatus: 'idle' }]);
  var ansBox = rows[0].querySelector('.output-answer');
  var ans = ansBox && ansBox.querySelector('.katex');
  var approxBox = rows[0].querySelector('.output-approx');
  var approx = approxBox && approxBox.querySelector('.katex');
  check('value 输出渲染主答案 KaTeX', !!ans);
  check('value 输出下方渲染灰色小数近似', !!approx);
  check('主答案是精确值（主题色）', ansBox && ansBox.querySelector('annotation').textContent === '\\frac{5}{2}', ansBox && ansBox.textContent);
  check('灰色小字是小数近似', approxBox && approxBox.querySelector('annotation').textContent === '2.5', approxBox && approxBox.textContent);
  var answerColor = ans && getComputedStyle(ansBox).color;
  check('答案颜色为主题色', answerColor === 'rgb(10, 132, 255)' || answerColor === 'rgb(77, 163, 255)', answerColor);
  var approxColor = approxBox && getComputedStyle(approxBox).color;
  check('小数近似颜色为灰色 tertiary', approxColor === 'rgb(152, 152, 157)' || approxColor === 'rgb(110, 110, 115)', approxColor);
  check('输出在输入下方（右下角布局）', rows[0].querySelector('.line-output').getBoundingClientRect().top >= rows[0].querySelector('.line-input').getBoundingClientRect().bottom - 1);

  // 没有精确形式（如无理数）：主答案直接是小数，不显示第二行
  nb.applyOutcomes([{ id: id1, kind: 'value', approxLatex: '1.41421356237', aiStatus: 'idle' }]);
  check('无精确值时主答案为小数', rows[0].querySelector('.output-answer annotation').textContent === '1.41421356237');
  check('无精确值时没有灰色第二行', !rows[0].querySelector('.output-approx'));

  nb.applyOutcomes([{ id: id1, kind: 'definition', aiStatus: 'idle' }]);
  check('definition 不显示输出', rows[0].querySelector('.line-output').children.length === 0);

  nb.applyOutcomes([{ id: id1, kind: 'needsAI', hint: '方程', aiStatus: 'idle' }]);
  var hint = rows[0].querySelector('.output-note.ai-hint');
  check('needsAI 显示 ⌘↩ 提示', hint && hint.textContent.indexOf('⌘↩') >= 0);

  // Enter 新建下一行
  mf.dispatchEvent(new KeyboardEvent('keydown', { key: 'Enter', code: 'Enter', keyCode: 13, which: 13, bubbles: true, cancelable: true, composed: true }));
  rows = document.querySelectorAll('.line');
  check('Enter 后新增一行', rows.length === 2, 'rows=' + rows.length);
  var id2 = rows[1] ? rows[1].dataset.id : '';
  check('新行被聚焦', rows[1] && rows[1].classList.contains('focused'));

  // 新行输入内容 + ⌘↩
  var mf2 = rows[1].querySelector('math-field');
  mf2.value = 'f\\left(x\\right)=x^2+2x';
  mf2.dispatchEvent(new Event('input', { bubbles: true, composed: true }));
  mf2.dispatchEvent(new KeyboardEvent('keydown', { key: 'Enter', code: 'Enter', keyCode: 13, which: 13, metaKey: true, bubbles: true, cancelable: true, composed: true }));

  // 空行 Enter + Backspace 删除
  mf2.value = '';
  mf2.dispatchEvent(new KeyboardEvent('keydown', { key: 'Enter', code: 'Enter', keyCode: 13, which: 13, bubbles: true, cancelable: true, composed: true }));
  rows = document.querySelectorAll('.line');
  check('再按 Enter 变 3 行', rows.length === 3, 'rows=' + rows.length);
  var mf3 = rows[2].querySelector('math-field');
  mf3.dispatchEvent(new KeyboardEvent('keydown', { key: 'Backspace', code: 'Backspace', keyCode: 8, which: 8, bubbles: true, cancelable: true, composed: true }));
  rows = document.querySelectorAll('.line');
  check('空行 Backspace 删除回到 2 行', rows.length === 2, 'rows=' + rows.length);

  // AI 状态渲染
  check('新行 id 为小写', id2 === id2.toLowerCase(), id2);
  nb.applyOutcomes([{ id: id2.toUpperCase(), kind: 'needsAI', aiStatus: 'running' }]);
  check('AI running 显示加载中', !!document.querySelector('.line[data-id="' + id2 + '"] .ai-pending'));
  nb.applyOutcomes([{ id: id2.toUpperCase(), kind: 'needsAI', aiStatus: 'done', aiAnswerLatex: 'x = \\frac{-2 \\pm \\sqrt{4-4c}}{2}' }]);
  var row2 = document.querySelector('.line[data-id="' + id2 + '"]');
  check('AI done 显示主题色答案', !!row2.querySelector('.ai-answer .katex') && row2.classList.contains('has-ai'));
  nb.applyOutcomes([{ id: id2.toUpperCase(), kind: 'needsAI', aiStatus: 'failed', aiError: 'HTTP 401' }]);
  check('AI failed 提示失败', !!row2.querySelector('.output-note.error'));

  // 删除按钮
  row2.querySelector('.delete-btn').click();
  check('删除按钮移除行', document.querySelectorAll('.line').length === 1);

  // 含未定义变量的代数式：本地化简结果（symbolic）
  nb.applyOutcomes([{ id: id1, kind: 'symbolic', latex: 'x^{2} + 2x + 1', aiStatus: 'idle' }]);
  var symRow = document.querySelector('.line[data-id="' + id1 + '"]');
  var symBox = symRow.querySelector('.output-answer.symbolic-answer');
  check('symbolic 渲染化简结果 KaTeX', !!(symBox && symBox.querySelector('.katex')), symBox && symBox.textContent);
  check('symbolic 主答案是化简式', symBox && symBox.querySelector('annotation').textContent === 'x^{2} + 2x + 1', symBox && symBox.querySelector('annotation').textContent);
  check('symbolic 只有一行（无灰色副行）', !symRow.querySelector('.output-approx'));
  var symColor = symBox && getComputedStyle(symBox).color;
  check('symbolic 主答案为主题色', symColor === 'rgb(10, 132, 255)' || symColor === 'rgb(77, 163, 255)', symColor);

  // 含已定义变量：主显示不代入的化简式，灰色小字显示代入后的数值（同精确值 / 小数近似）
  nb.applyOutcomes([{ id: id1, kind: 'symbolicValue', latex: '2x + 1', approxLatex: '5', aiStatus: 'idle' }]);
  var svPrimary = symRow.querySelector('.output-answer');
  var svSecondary = symRow.querySelector('.output-approx');
  check('symbolicValue 主显示不代入的化简式', svPrimary && svPrimary.querySelector('annotation').textContent === '2x + 1', svPrimary && svPrimary.querySelector('annotation').textContent);
  check('symbolicValue 灰色小字显示代入后数值', svSecondary && svSecondary.querySelector('annotation').textContent === '5', svSecondary && svSecondary.querySelector('annotation').textContent);
  var svSecondaryColor = svSecondary && getComputedStyle(svSecondary).color;
  check('symbolicValue 副行是灰色 tertiary', svSecondaryColor === 'rgb(152, 152, 157)' || svSecondaryColor === 'rgb(110, 110, 115)', svSecondaryColor);
  var svPrimaryColor = svPrimary && getComputedStyle(svPrimary).color;
  check('symbolicValue 主行为主题色', svPrimaryColor === 'rgb(10, 132, 255)' || svPrimaryColor === 'rgb(77, 163, 255)', svPrimaryColor);

  nb.applyOutcomes([{ id: id1, kind: 'symbolicValue', latex: '\\frac{1}{2}a', approxLatex: '1.5', exactLatex: '\\frac{3}{2}', aiStatus: 'idle' }]);
  svSecondary = symRow.querySelector('.output-approx');
  check('symbolicValue 有精确分数时副行优先显示分数', svSecondary && svSecondary.querySelector('annotation').textContent === '\\frac{3}{2}', svSecondary && svSecondary.querySelector('annotation').textContent);

  // 化简不了（符号分母 / 根式 / 三角）：提示 ⌘↩ 化简
  nb.applyOutcomes([{ id: id1, kind: 'needsAI', hint: '化简代数式（含未定义变量：x）', aiStatus: 'idle' }]);
  var simplifyHint = symRow.querySelector('.output-note.ai-hint');
  check('化简意图的 needsAI 显示 ⌘↩ 化简', simplifyHint && simplifyHint.textContent.indexOf('化简') >= 0, simplifyHint && simplifyHint.textContent);
  nb.applyOutcomes([{ id: id1, kind: 'needsAI', hint: '方程，按 ⌘↩ 交给 AI', aiStatus: 'idle' }]);
  simplifyHint = symRow.querySelector('.output-note.ai-hint');
  check('普通 needsAI 仍显示 ⌘↩ 交给 AI', simplifyHint && simplifyHint.textContent.indexOf('交给 AI') >= 0 && simplifyHint.textContent.indexOf('化简') < 0, simplifyHint && simplifyHint.textContent);
  nb.applyOutcomes([{ id: id1, kind: 'empty', aiStatus: 'idle' }]);

  // 函数 / 大型运算面板：insertTemplate 插入到当前聚焦行（MathLive 占位框）
  check('insertTemplate 已暴露', typeof nb.insertTemplate === 'function');
  nb.insertTemplate('\\sin\\left(#?\\right)');
  var mfInsert = document.querySelector('.line[data-id="' + id1 + '"] math-field');
  check('函数模板插入当前行', mfInsert && mfInsert.value.indexOf('\\sin') >= 0 && mfInsert.value.indexOf('\\placeholder{}') >= 0, mfInsert && mfInsert.value);
  nb.insertTemplate('\\frac{#?}{#?}');
  check('分式模板插入后残留占位', mfInsert.value.indexOf('\\frac{\\placeholder{}}') >= 0, mfInsert.value);
  nb.insertTemplate('\\text{化简：}#?');
  check('中文 AI 运算模板可插入', mfInsert.value.indexOf('化简') >= 0, mfInsert.value);

  // let 前缀：保存的 "let x = 3" 拆成红色等宽粗体 let + MathLive "x = 3"
  nb.setLines([{ id: id1, latex: 'let x = 3' }], id1);
  var rowLet = document.querySelector('.line[data-id="' + id1 + '"]');
  var mfLet = rowLet.querySelector('math-field');
  var prefixLet = rowLet.querySelector('.let-prefix');
  check('setLines 拆出 let 前缀', rowLet.classList.contains('is-let') && mfLet.value === 'x = 3', mfLet.value);
  check('let 前缀文本为 let', prefixLet && prefixLet.textContent === 'let', prefixLet && prefixLet.textContent);
  var letStyle = getComputedStyle(prefixLet);
  check('let 前缀可见', letStyle.display !== 'none', letStyle.display);
  check('let 前缀是红色', letStyle.color === 'rgb(217, 45, 32)' || letStyle.color === 'rgb(255, 69, 58)', letStyle.color);
  check('let 前缀是粗体', parseInt(letStyle.fontWeight, 10) >= 700, letStyle.fontWeight);
  check('let 前缀是等宽编程字体', /Mono|Menlo|monospace/i.test(letStyle.fontFamily), letStyle.fontFamily);

  // 点击前缀取消 let
  prefixLet.click();
  check('点击 let 前缀取消定义模式', !rowLet.classList.contains('is-let') && getComputedStyle(prefixLet).display === 'none', getComputedStyle(prefixLet).display);

  // 在 MathLive 行首键入 let 自动提升为前缀（行中 let 不提升）
  mfLet.value = 'let';
  mfLet.dispatchEvent(new Event('input', { bubbles: true, composed: true }));
  check('行首键入 let 自动变成前缀', rowLet.classList.contains('is-let') && mfLet.value === '', mfLet.value);
  mfLet.value = 'x = 3';
  mfLet.dispatchEvent(new Event('input', { bubbles: true, composed: true }));
  nb.applyOutcomes([{ id: id1, kind: 'definition', aiStatus: 'done', aiAnswerLatex: 'x = 3', message: 'x = 3' }]);
  check('let 定义行 AI 完成显示答案', !!rowLet.querySelector('.ai-answer .katex'));

  nb.applyOutcomes([{ id: id1, kind: 'failure', aiStatus: 'done', aiAnswerLatex: 'x = \\pm 2', message: 'AI 答案不是单一数值，无法绑定为变量 x' }]);
  var letErr = rowLet.querySelector('.output-note.error');
  check('let 定义无法绑定时显示原因', !!letErr && letErr.textContent.indexOf('单一数值') >= 0, letErr && letErr.textContent);

  nb.applyOutcomes([{ id: id1, kind: 'unbound', aiStatus: 'done', aiAnswerLatex: 'x = \\pm 2', message: 'AI 答案不是单一数值；答案已显示，但未绑定为变量 x' }]);
  var letUnbound = rowLet.querySelector('.output-note:not(.error)');
  check('let 多解显示中性说明而非红错', !!letUnbound && !rowLet.querySelector('.output-note.error') && letUnbound.textContent.indexOf('未绑定') >= 0, letUnbound && letUnbound.textContent);

  nb.applyOutcomes([{ id: id1, kind: 'needsAI', hint: '求解 x', aiStatus: 'idle' }]);
  var letHint = rowLet.querySelector('.output-note.ai-hint');
  check('let 行 needsAI 提示完成定义', !!letHint && letHint.textContent.indexOf('完成定义') >= 0, letHint && letHint.textContent);

  // 取消前缀后，行中 let 不应被提升
  prefixLet.click();
  mfLet.value = 'x + let';
  mfLet.dispatchEvent(new Event('input', { bubbles: true, composed: true }));
  check('行中 let 不提升为前缀', !rowLet.classList.contains('is-let') && getComputedStyle(prefixLet).display === 'none', mfLet.value);

  // 行首 Backspace：有内容时只删红色 let 前缀，不删公式；空内容时不删行
  nb.setLines([{ id: id1, latex: 'let x = 3' }], id1);
  var rowDel = document.querySelector('.line[data-id="' + id1 + '"]');
  var mfDel = rowDel.querySelector('math-field');
  mfDel.focus();
  try { mfDel.position = 0; } catch (error) { /* 忽略 */ }
  mfDel.dispatchEvent(new KeyboardEvent('keydown', { key: 'Backspace', code: 'Backspace', keyCode: 8, which: 8, bubbles: true, cancelable: true, composed: true }));
  check('行首 Backspace 删掉 let 前缀', !rowDel.classList.contains('is-let'), rowDel.className);
  check('删 let 前缀保留后面的公式', mfDel.value === 'x = 3' && document.querySelectorAll('.line').length === 1, mfDel.value);

  nb.setLines([{ id: id1, latex: 'let ' }], id1);
  rowDel = document.querySelector('.line[data-id="' + id1 + '"]');
  mfDel = rowDel.querySelector('math-field');
  check('只有 let 前缀时行标记为 is-let', rowDel.classList.contains('is-let'));
  mfDel.focus();
  mfDel.dispatchEvent(new KeyboardEvent('keydown', { key: 'Backspace', code: 'Backspace', keyCode: 8, which: 8, bubbles: true, cancelable: true, composed: true }));
  check('空内容 let 行 Backspace 只删前缀不删行', !rowDel.classList.contains('is-let') && document.querySelectorAll('.line').length === 1, rowDel.className);

  // 光标不在行首时 Backspace 不删 let（让 MathLive 正常删字符）
  nb.setLines([{ id: id1, latex: 'let x = 3' }], id1);
  rowDel = document.querySelector('.line[data-id="' + id1 + '"]');
  mfDel = rowDel.querySelector('math-field');
  mfDel.focus();
  try { mfDel.position = mfDel.lastOffset; } catch (error) { /* 忽略 */ }
  mfDel.dispatchEvent(new KeyboardEvent('keydown', { key: 'Backspace', code: 'Backspace', keyCode: 8, which: 8, bubbles: true, cancelable: true, composed: true }));
  check('光标不在行首时不删 let 前缀', rowDel.classList.contains('is-let'), rowDel.className);

  // meet 关键字：红色等宽粗体，行内拆成「左 | meet | 右」两段输入框
  nb.setLines([{ id: id1, latex: 'let f(x) meet f(2x)=1' }], id1);
  var rowMeet = document.querySelector('.line[data-id="' + id1 + '"]');
  var meetFields = rowMeet.querySelectorAll('math-field');
  var meetPrefix = rowMeet.querySelector('.meet-prefix');
  check('setLines 拆出 meet 条件行', rowMeet.classList.contains('has-meet') && rowMeet.classList.contains('is-let') && meetFields.length === 2, meetFields.length);
  check('meet 左侧保留 let 目标', meetFields[0] && meetFields[0].value === 'f(x)', meetFields[0] && meetFields[0].value);
  check('meet 右侧保留条件式', meetFields[1] && meetFields[1].value === 'f(2x)=1', meetFields[1] && meetFields[1].value);
  check('meet 关键字文本为 meet', meetPrefix && meetPrefix.textContent === 'meet', meetPrefix && meetPrefix.textContent);
  var meetStyle = getComputedStyle(meetPrefix);
  check('meet 关键字可见', meetStyle.display !== 'none', meetStyle.display);
  check('meet 关键字是红色', meetStyle.color === 'rgb(217, 45, 32)' || meetStyle.color === 'rgb(255, 69, 58)', meetStyle.color);
  check('meet 关键字是粗体', parseInt(meetStyle.fontWeight, 10) >= 700, meetStyle.fontWeight);
  check('meet 关键字是等宽编程字体', /Mono|Menlo|monospace/i.test(meetStyle.fontFamily), meetStyle.fontFamily);
  check('meet 关键字在左框之后、右框之前', meetFields[0].nextElementSibling === meetPrefix && meetPrefix.nextElementSibling === meetFields[1],
    meetFields[0].nextElementSibling && meetFields[0].nextElementSibling.className);

  // 在 let 行里敲出 meet 自动拆成关键字（MathLive 可能不留空格）
  nb.setLines([{ id: id1, latex: 'let f(x)' }], id1);
  var rowTypedMeet = document.querySelector('.line[data-id="' + id1 + '"]');
  var mfTypedMeet = rowTypedMeet.querySelector('math-field');
  mfTypedMeet.value = 'f(x)meetf(2x)=1';
  mfTypedMeet.dispatchEvent(new Event('input', { bubbles: true, composed: true }));
  var typedMeetFields = rowTypedMeet.querySelectorAll('math-field');
  check('键入 meet 自动拆成关键字', rowTypedMeet.classList.contains('has-meet') && typedMeetFields.length === 2, typedMeetFields.length);
  check('键入 meet 后左框留下 f(x)', typedMeetFields[0] && typedMeetFields[0].value === 'f(x)', typedMeetFields[0] && typedMeetFields[0].value);
  check('键入 meet 后右框是条件式', typedMeetFields[1] && typedMeetFields[1].value === 'f(2x)=1', typedMeetFields[1] && typedMeetFields[1].value);
  var typedMeetPrefix = rowTypedMeet.querySelector('.meet-prefix');
  var typedMeetStyle = typedMeetPrefix ? getComputedStyle(typedMeetPrefix) : null;
  check('键入的 meet 也显示为红色关键字', !!typedMeetStyle && typedMeetStyle.display !== 'none' && (typedMeetStyle.color === 'rgb(217, 45, 32)' || typedMeetStyle.color === 'rgb(255, 69, 58)'), typedMeetStyle && typedMeetStyle.color);

  // 右框行首 Backspace：删掉红色 meet 关键字并把两边拼回一个输入框
  var rhsTyped = typedMeetFields[1];
  rhsTyped.focus();
  try { rhsTyped.position = 0; } catch (error) { /* 忽略 */ }
  rhsTyped.dispatchEvent(new KeyboardEvent('keydown', { key: 'Backspace', code: 'Backspace', keyCode: 8, which: 8, bubbles: true, cancelable: true, composed: true }));
  var mergedMeetFields = rowTypedMeet.querySelectorAll('math-field');
  check('右框行首 Backspace 删掉 meet 关键字', !rowTypedMeet.classList.contains('has-meet') && !rowTypedMeet.querySelector('.meet-prefix') && mergedMeetFields.length === 1, mergedMeetFields.length);
  check('删 meet 后两边公式拼回', mergedMeetFields[0].value === 'f(x)f(2x)=1', mergedMeetFields[0].value);

  // 点击 meet 关键字也能取消条件拆行
  nb.setLines([{ id: id1, latex: 'let f(x) meet f(2x)=1' }], id1);
  rowMeet = document.querySelector('.line[data-id="' + id1 + '"]');
  rowMeet.querySelector('.meet-prefix').click();
  check('点击 meet 关键字取消条件拆行', !rowMeet.classList.contains('has-meet') && rowMeet.querySelectorAll('math-field').length === 1, rowMeet.querySelectorAll('math-field').length);

  // 非 let 行里的 meet / 等号右边的 meet 都不当成关键字
  nb.setLines([{ id: id1, latex: 'x + ' }], id1);
  var rowPlain = document.querySelector('.line[data-id="' + id1 + '"]');
  var mfPlain = rowPlain.querySelector('math-field');
  mfPlain.value = 'f(x)meetf(2x)';
  mfPlain.dispatchEvent(new Event('input', { bubbles: true, composed: true }));
  check('非 let 行的 meet 不拆成关键字', !rowPlain.classList.contains('has-meet') && rowPlain.querySelectorAll('math-field').length === 1, rowPlain.querySelectorAll('math-field').length);

  nb.setLines([{ id: id1, latex: 'let x = ' }], id1);
  var rowRhsMeet = document.querySelector('.line[data-id="' + id1 + '"]');
  var mfRhsMeet = rowRhsMeet.querySelector('math-field');
  mfRhsMeet.value = 'x = meet';
  mfRhsMeet.dispatchEvent(new Event('input', { bubbles: true, composed: true }));
  check('等号右边的 meet 不拆成关键字', !rowRhsMeet.classList.contains('has-meet') && rowRhsMeet.querySelectorAll('math-field').length === 1, rowRhsMeet.querySelectorAll('math-field').length);

  // meet 条件行 ⌘↩：execute 带上完整 `let 左边 meet 右边`
  nb.setLines([{ id: id1, latex: 'let f(x) meet f(2x)=1' }], id1);
  rowMeet = document.querySelector('.line[data-id="' + id1 + '"]');
  var rhsForExec = rowMeet.querySelectorAll('math-field')[1];
  rhsForExec.dispatchEvent(new KeyboardEvent('keydown', { key: 'Enter', code: 'Enter', keyCode: 13, which: 13, metaKey: true, bubbles: true, cancelable: true, composed: true }));
  var meetSync = rowMeet.querySelectorAll('math-field');
  check('meet 行保留两个输入框', meetSync.length === 2, meetSync.length);

  // 联立大括号：Shift+Enter 展开大括号（当前内容成为第一条式子 + 一条空式子）
  nb.setLines([{ id: id1, latex: 'x+y=3' }], id1);
  var rowSys = document.querySelector('.line[data-id="' + id1 + '"]');
  var sysMf = rowSys.querySelector('math-field');
  sysMf.dispatchEvent(new KeyboardEvent('keydown', { key: 'Enter', code: 'Enter', keyCode: 13, which: 13, shiftKey: true, bubbles: true, cancelable: true, composed: true }));
  var sysFields = rowSys.querySelectorAll('math-field');
  check('Shift+Enter 展开联立大括号', rowSys.classList.contains('has-system') && sysFields.length === 2, 'fields=' + sysFields.length);
  check('大括号是 SVG 花括号', !!rowSys.querySelector('.system-brace svg path'));
  check('原内容成为第一条式子', sysFields[0] && sysFields[0].value === 'x+y=3', sysFields[0] && sysFields[0].value);
  check('第二条式子为空并聚焦', sysFields[1] && sysFields[1].value === '' && rowSys.classList.contains('focused'), sysFields[1] && sysFields[1].value);
  var braceRect = rowSys.querySelector('.system-brace').getBoundingClientRect();
  var stackRect = rowSys.querySelector('.system-fields').getBoundingClientRect();
  check('花括号在式子左侧', braceRect.width >= 8 && braceRect.left < stackRect.left, braceRect.left + '|' + stackRect.left + '|' + braceRect.width);

  // 输入第二条式子后，在联立块内再按 Shift+Enter：追加第三条
  sysFields[1].value = 'x-y=1';
  sysFields[1].dispatchEvent(new Event('input', { bubbles: true, composed: true }));
  sysFields[1].dispatchEvent(new KeyboardEvent('keydown', { key: 'Enter', code: 'Enter', keyCode: 13, which: 13, shiftKey: true, bubbles: true, cancelable: true, composed: true }));
  sysFields = rowSys.querySelectorAll('math-field');
  check('联立块内 Shift+Enter 追加第三条式子', rowSys.classList.contains('has-system') && sysFields.length === 3, 'fields=' + sysFields.length);
  check('追加的式子排在第二条之后且为空', sysFields[2] && sysFields[2].value === '' && sysFields[1].value === 'x-y=1', sysFields[1].value + '|' + (sysFields[2] && sysFields[2].value));

  // 空式子 Backspace：删掉这一条（仍保留大括号）
  sysFields[2].dispatchEvent(new KeyboardEvent('keydown', { key: 'Backspace', code: 'Backspace', keyCode: 8, which: 8, bubbles: true, cancelable: true, composed: true }));
  check('空式子 Backspace 删掉最后一条', rowSys.classList.contains('has-system') && rowSys.querySelectorAll('math-field').length === 2, rowSys.querySelectorAll('math-field').length);

  // 只有两条时删掉空的一条：收拢回普通单行，保留另一条内容
  nb.setLines([{ id: id1, latex: '\\begin{cases} x+y=3 \\\\ \\end{cases}' }], id1);
  rowSys = document.querySelector('.line[data-id="' + id1 + '"]');
  sysFields = rowSys.querySelectorAll('math-field');
  check('尾部空式子还原为空白输入框', rowSys.classList.contains('has-system') && sysFields.length === 2 && sysFields[1].value === '', sysFields.length + '|' + (sysFields[1] && sysFields[1].value));
  sysFields[1].dispatchEvent(new KeyboardEvent('keydown', { key: 'Backspace', code: 'Backspace', keyCode: 8, which: 8, bubbles: true, cancelable: true, composed: true }));
  check('删到只剩一条式子收拢回普通行', !rowSys.classList.contains('has-system') && !rowSys.querySelector('.system-brace') && rowSys.querySelectorAll('math-field').length === 1, 'fields=' + rowSys.querySelectorAll('math-field').length);
  check('收拢后保留原来的式子', rowSys.querySelector('math-field').value === 'x+y=3', rowSys.querySelector('math-field').value);

  // 保存的 LaTeX 还原：\begin{cases} ... \end{cases} → 大括号多条输入框
  nb.setLines([{ id: id1, latex: '\\begin{cases} x+y=3 \\\\ x-y=1 \\end{cases}' }], id1);
  rowSys = document.querySelector('.line[data-id="' + id1 + '"]');
  sysFields = rowSys.querySelectorAll('math-field');
  check('setLines 还原联立大括号为两条式子', rowSys.classList.contains('has-system') && sysFields.length === 2, 'fields=' + sysFields.length);
  check('还原后两条式子内容正确', sysFields[0] && sysFields[0].value === 'x+y=3' && sysFields[1] && sysFields[1].value === 'x-y=1', sysFields[0].value + '|' + sysFields[1].value);

  // 联立行 ⌘↩：execute 携带完整 \begin{cases} ... \end{cases}
  sysFields[1].dispatchEvent(new KeyboardEvent('keydown', { key: 'Enter', code: 'Enter', keyCode: 13, which: 13, metaKey: true, bubbles: true, cancelable: true, composed: true }));

  // 联立行的 ⌘↩ 提示
  nb.applyOutcomes([{ id: id1, kind: 'needsAI', hint: '联立式（大括号内多个式子同时成立），按 ⌘↩ 交给 AI', aiStatus: 'idle' }]);
  var sysHint = rowSys.querySelector('.output-note.ai-hint');
  check('联立行 needsAI 提示显示 ⌘↩ 解联立式', !!sysHint && sysHint.textContent.indexOf('解联立') >= 0, sysHint && sysHint.textContent);

  // 联立行 AI 答案渲染在行尾
  nb.applyOutcomes([{ id: id1, kind: 'needsAI', aiStatus: 'done', aiAnswerLatex: 'x = 2,\\ y = 1', hint: '联立式' }]);
  check('联立行 AI 答案渲染在行尾', !!rowSys.querySelector('.ai-answer .katex'));

  // let 行按 Shift+Enter 不变成联立
  nb.setLines([{ id: id1, latex: 'let x = 3' }], id1);
  var rowLetShift = document.querySelector('.line[data-id="' + id1 + '"]');
  var mfLetShift = rowLetShift.querySelector('math-field');
  mfLetShift.dispatchEvent(new KeyboardEvent('keydown', { key: 'Enter', code: 'Enter', keyCode: 13, which: 13, shiftKey: true, bubbles: true, cancelable: true, composed: true }));
  check('let 行 Shift+Enter 不变成联立', !rowLetShift.classList.contains('has-system') && rowLetShift.classList.contains('is-let'), rowLetShift.className);

  // 再把这一行恢复成单行 let 状态，保持最终仍是一行
  nb.setLines([{ id: id1, latex: 'let x = 3' }], id1);

  return JSON.stringify({ results: results, ids: { id1: id1, id2: id2 } });
})();
