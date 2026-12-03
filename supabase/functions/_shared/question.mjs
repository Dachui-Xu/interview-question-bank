export const categories = { written: '笔试', interview: '面试' };
export const recruitmentLabels = { campus: '校招', experienced: '社招', internship: '实习', unspecified: '未填写' };
export const masteryLabels = { known: '会', unsure: '模糊', unknown: '不会' };
export const difficultyLabels = { unspecified: '未标注', easy: '简单', medium: '中等', hard: '困难' };
export const questionTypeLabels = {
  unspecified: '未指定', single_choice: '单选', multiple_choice: '多选', true_false: '判断', programming: '编程题',
};
export const programmingLanguageLabels = { c: 'C 语言', cpp: 'C++' };

export const emptyQuestion = {
  category: 'interview', recruitment: 'unspecified', difficulty: 'unspecified',
  question_type: 'unspecified', programming_language: 'unspecified', topic: '',
  prompt: '', answer: '', company: '', source: '', tags: [], notes: '',
};

export const textFields = {
  topic: { label: '主题', max: 160 },
  prompt: { label: '题干', max: 12000 },
  answer: { label: '参考答案', max: 24000 },
  company: { label: '公司', max: 120 },
  source: { label: '来源', max: 2048 },
  notes: { label: '补充说明', max: 12000 },
};

const markdownFields = new Set(['prompt', 'answer', 'notes']);

export function normalizeQuestion(input) {
  if (!input || typeof input !== 'object' || Array.isArray(input)) {
    throw new Error('每题需要是一个 JSON 对象');
  }
  if (typeof input.category !== 'string' || !Object.hasOwn(categories, input.category)) {
    throw new Error('类别应为 written 或 interview');
  }
  const recruitment = input.recruitment ?? 'unspecified';
  if (typeof recruitment !== 'string' || !Object.hasOwn(recruitmentLabels, recruitment)) {
    throw new Error('招聘类型应为 campus、experienced、internship 或 unspecified');
  }
  const content = { category: input.category, recruitment };

  const difficulty = input.difficulty ?? 'unspecified';
  if (typeof difficulty !== 'string' || !Object.hasOwn(difficultyLabels, difficulty)) {
    throw new Error('难度应为 unspecified、easy、medium 或 hard');
  }
  content.difficulty = difficulty;

  const questionType = input.question_type ?? 'unspecified';
  if (typeof questionType !== 'string' || !Object.hasOwn(questionTypeLabels, questionType)) {
    throw new Error('题目类型无效');
  }
  const programmingLanguage = input.programming_language ?? 'unspecified';
  if (questionType === 'programming') {
    if (typeof programmingLanguage !== 'string' || !Object.hasOwn(programmingLanguageLabels, programmingLanguage)) {
      throw new Error('编程题请选择 C 语言或 C++');
    }
  } else if (programmingLanguage !== 'unspecified') {
    throw new Error('只有编程题可以设置编程语言');
  }
  content.question_type = questionType;
  content.programming_language = programmingLanguage;

  const choices = questionType === 'true_false' ? ['正确', '错误'] : input.choices ?? [];
  if (!Array.isArray(choices) || choices.some(choice => typeof choice !== 'string' || !choice.trim() || choice.length > 500)) {
    throw new Error('选项内容不能为空且不超过 500 字符');
  }
  const correctAnswers = input.correct_answers ?? [];
  if (!Array.isArray(correctAnswers) || correctAnswers.some(index => !Number.isInteger(index) || index < 0)) {
    throw new Error('正确选项格式无效');
  }
  if (questionType === 'single_choice' || questionType === 'multiple_choice') {
    if ((choices.length || correctAnswers.length) && (choices.length < 2 || choices.length > 12)) {
      throw new Error('选择题需要 2 到 12 个选项');
    }
    if (choices.length && (new Set(correctAnswers).size !== correctAnswers.length
      || correctAnswers.some(index => index >= choices.length)
      || (questionType === 'single_choice' ? correctAnswers.length !== 1 : correctAnswers.length < 1))) {
      throw new Error(questionType === 'single_choice' ? '单选题请选择一个正确选项' : '多选题至少选择一个正确选项');
    }
  } else if (questionType === 'true_false') {
    if (correctAnswers.length !== 1 || ![0, 1].includes(correctAnswers[0])) {
      throw new Error('判断题请选择正确或错误');
    }
  } else if (choices.length || correctAnswers.length) {
    throw new Error('只有选择题可以设置选项');
  }
  content.choices = choices.map(choice => choice.trim());
  content.correct_answers = correctAnswers;

  for (const [field, { label, max }] of Object.entries(textFields)) {
    const value = input[field] ?? '';
    if (typeof value !== 'string') throw new Error(`${label}应为文字`);
    if (value.includes('\0')) throw new Error(`${label}含有无效字符`);
    const trimmed = value.trim();
    content[field] = markdownFields.has(field) && trimmed ? value : trimmed;
    if (content[field].length > max) throw new Error(`${label}最多 ${max} 字符`);
  }
  if (!content.prompt) throw new Error('请填写题干');

  const tags = input.tags ?? [];
  if (!Array.isArray(tags)) throw new Error('知识点应为文字数组');
  if (tags.some(tag => typeof tag !== 'string' || tag.includes('\0') || tag.trim().length > 40)) {
    throw new Error('知识点应为不超过 40 字符的文字');
  }
  content.tags = [...new Set(tags.map(tag => tag.trim()).filter(Boolean))];
  if (content.tags.length > 20) throw new Error('每题最多添加 20 个知识点');
  return content;
}

export function parseQuestionFile(text) {
  let file;
  try {
    file = JSON.parse(text.replace(/^\uFEFF/, ''));
  } catch {
    throw new Error('无法解析 JSON 文件');
  }
  if (file?.schemaVersion !== 1 || !Array.isArray(file.questions)) {
    throw new Error('请选择 schemaVersion 为 1 且包含 questions 数组的 JSON 文件');
  }
  if (!file.questions.length) throw new Error('文件中没有题目');
  return file.questions.map((question, index) => {
    try {
      return normalizeQuestion(question);
    } catch (error) {
      throw new Error(`第 ${index + 1} 题 · ${error.message}`);
    }
  });
}

export function sourceUrl(value) {
  if (!/^https?:\/\//i.test(value) || /\s/.test(value)) return null;
  try {
    return new URL(value).href;
  } catch {
    return null;
  }
}

export function topicKey({ topic, company, category, recruitment }) {
  return topic ? JSON.stringify([topic, company, category, recruitment]) : '';
}
