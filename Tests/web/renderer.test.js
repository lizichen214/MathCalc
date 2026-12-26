const assert = require('assert');
const { renderAnswerMarkdown } = require('../../Web/renderer.js');

let passed = 0, failed = 0;
function check(cond, msg) { if (cond) { passed++; } else { failed++; console.log('✗ ' + msg); } }

// 1. 截图里的真实回答片段：\[...\] 与 \(...\)
const sample = `【答案】实数解为
\\[
x\\approx \\pm 1.75882
\\]
（即 \\(x\\approx 1.75882\\) 或 \\(x\\approx -1.75882\\)）。无简单精确形式。

【步骤】令
\\[
f(x)=\\cos x+2x^2-6
\\]
因为 \\(\\cos x\\) 与 \\(x^2\\) 都是偶函数，所以 \\(f(x)\\) 为偶函数，解成对出现。先考虑 \\(x>0\\)。
\\[
f'(x)=4x-\\sin x>3x>0 \\quad (x>0)
\\]
故 \\(f(x)\\) 在 \\((0,+\\infty)\\) 上严格递增，正根唯一。`;
const r1 = renderAnswerMarkdown(sample);
check(r1.mathCount === 11, '截图样例应识别 11 段公式，实际 ' + r1.mathCount);
check(r1.html.includes('class="katex"'), '应产出 KaTeX HTML');
check(r1.html.includes('math-display'), '应包含独立公式块');
const visible1 = r1.html.replace(/<annotation[\s\S]*?<\/annotation>/g, '');
check(!visible1.includes('\\[') && !visible1.includes('\\approx') && !visible1.includes('\\('), '可见 HTML 不应残留原始 LaTeX 定界符/命令');
check(!r1.html.includes('MATHXPH'), '不应残留占位符');
check(r1.html.includes('【答案】'), '正文应保留');

// 2. Markdown：标题、加粗、列表、行内代码、代码块（里面的 $ 不抽取）
const md = `## 小结\n\n**结论**：令 $g(x)=x^2+1$，则 \`g(1)=2\`。\n\n- 第一项\n- 第二项\n\n\`\`\`python\n# $x$ 不是公式\nprint("hi")\n\`\`\`\n`;
const r2 = renderAnswerMarkdown(md);
check(r2.mathCount === 1, '代码块里的 $ 不应被当作公式，实际 mathCount=' + r2.mathCount);
check(r2.html.includes('<h2'), '应渲染标题');
check(r2.html.includes('<strong>'), '应渲染加粗');
check(r2.html.includes('<li>'), '应渲染列表');
check(r2.html.includes('$x$'), '代码块内 $x$ 原样保留');
check(r2.html.includes('<code'), '应渲染代码');

// 3. $$...$$ 与跨行独立公式
const r3 = renderAnswerMarkdown('前文\n$$\n\\frac{1}{2} + \\sqrt{4}\n$$\n后文');
check(r3.mathCount === 1 && r3.html.includes('math-display'), '$$...$$ 独立公式');
check(r3.html.includes('前文') && r3.html.includes('后文'), '前后文字保留');

// 4. 行内公式紧贴中文
const r4 = renderAnswerMarkdown('所以\\(x=1\\)时取最小值');
check(r4.mathCount === 1 && r4.html.includes('katex') && r4.html.includes('所以') && r4.html.includes('时取最小值'), '紧贴中文的行内公式');

// 5. 未闭合的定界符不崩溃，原样保留
const r5 = renderAnswerMarkdown('坏的 \\(x+1');
check(r5.mathCount === 0 && r5.html.includes('x+1'), '未闭合公式原样保留');

// 6. 非法 LaTeX 不抛异常（KaTeX throwOnError=false）
const r6 = renderAnswerMarkdown('坏公式 $\\frac{1}{$ 结束');
check(r6.mathCount === 1 && r6.html.includes('katex'), '语法错误的公式不崩溃');

// 7. 空输入
const r7 = renderAnswerMarkdown('');
check(r7.mathCount === 0 && r7.html.trim() === '', '空输入');

// 8. 表格（GFM）
const r8 = renderAnswerMarkdown('| 方法 | 结果 |\n|---|---|\n| 数值解 | ~1.7588 |');
check(r8.html.includes('<table') && r8.html.includes('<td'), 'GFM 表格');

console.log(`Web renderer 测试：${passed} 通过，${failed} 失败`);
process.exit(failed === 0 ? 0 : 1);
