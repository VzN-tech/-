import { CommonConstants } from '../common/constants/CommonConstants';

/** 洛茜的状态 */
export enum VoiceState {
  /** 未唤醒：只在累计呼唤次数 */
  SLEEPING = 'sleeping',
  /** 已唤醒：可以接收指令 */
  AWAKE = 'awake'
}

/** 解析出的意图类型 */
export enum IntentKind {
  NONE = 'none',
  TURN_ON = 'on',
  TURN_OFF = 'off',
  SET_BRIGHT = 'bright',
  SET_TEMP = 'temp',
  UNKNOWN = 'unknown'
}

/** 一条意图：要对哪个设备做什么 */
export class Intent {
  kind: IntentKind;
  /** 设备关键词：灯 / 空调 / 风扇 / 窗帘 / 插座 / 空串 */
  target: string;
  /** 数值，-1 表示没有 */
  value: number;

  constructor(kind: IntentKind, target: string, value: number) {
    this.kind = kind;
    this.target = target;
    this.value = value;
  }

  isCommand(): boolean {
    return this.kind === IntentKind.TURN_ON || this.kind === IntentKind.TURN_OFF
      || this.kind === IntentKind.SET_BRIGHT || this.kind === IntentKind.SET_TEMP;
  }
}

/** 一次「听到一句话」的处理结果 */
export class VoiceReply {
  state: VoiceState;
  /** 回给用户的文字（洛茜说的话） */
  reply: string;
  intent: Intent;
  /** 这一句是否刚好完成唤醒 */
  woke: boolean;

  constructor(state: VoiceState, reply: string, intent: Intent, woke: boolean) {
    this.state = state;
    this.reply = reply;
    this.intent = intent;
    this.woke = woke;
  }
}

/**
 * 洛茜的唤醒 + 指令解析。
 *
 * 唤醒规则：连续喊两次「洛茜」才唤醒。
 *  - 两句分开喊，间隔不超过 WAKE_WINDOW_MS；
 *  - 或一句话里连喊两次（如「洛茜洛茜」）。
 * 唤醒后 LISTEN_TIMEOUT_MS 内有效，超时自动回到休眠。
 */
export class VoiceParser {
  private state: VoiceState = VoiceState.SLEEPING;
  private hits: number = 0;
  private firstHitAt: number = 0;
  private awakeAt: number = 0;

  getState(): VoiceState {
    return this.state;
  }

  /** 还差几次呼唤 */
  remaining(): number {
    const left: number = CommonConstants.WAKE_TIMES - this.hits;
    return left > 0 ? left : 0;
  }

  reset(): void {
    this.state = VoiceState.SLEEPING;
    this.hits = 0;
    this.firstHitAt = 0;
    this.awakeAt = 0;
  }

  /** 处理一句话。now 用 Date.now() 传入，方便测试时构造时间 */
  hear(utterance: string, now: number): VoiceReply {
    const text: string = utterance.trim();
    if (text.length === 0) {
      return new VoiceReply(this.state, '（没有听到内容）', new Intent(IntentKind.NONE, '', -1), false);
    }

    // 唤醒后超时，回到休眠
    if (this.state === VoiceState.AWAKE && now - this.awakeAt > CommonConstants.LISTEN_TIMEOUT_MS) {
      this.state = VoiceState.SLEEPING;
      this.hits = 0;
      this.firstHitAt = 0;
    }

    const calls: number = VoiceParser.countOf(text, CommonConstants.BUTLER_NAME);

    if (this.state === VoiceState.SLEEPING) {
      if (calls === 0) {
        return new VoiceReply(this.state,
          `洛茜在休息，连喊两声「${CommonConstants.BUTLER_NAME}」可以唤醒。`,
          new Intent(IntentKind.NONE, '', -1), false);
      }
      // 超过时间窗就重新计数
      if (this.firstHitAt === 0 || now - this.firstHitAt > CommonConstants.WAKE_WINDOW_MS) {
        this.hits = 0;
        this.firstHitAt = now;
      }
      this.hits += calls;
      if (this.hits >= CommonConstants.WAKE_TIMES) {
        this.state = VoiceState.AWAKE;
        this.awakeAt = now;
        this.hits = 0;
        this.firstHitAt = 0;
        return new VoiceReply(this.state, '我在，请说指令。', new Intent(IntentKind.NONE, '', -1), true);
      }
      return new VoiceReply(this.state,
        `（听到第 ${this.hits} 次，再喊 ${this.remaining()} 次就唤醒）`,
        new Intent(IntentKind.NONE, '', -1), false);
    }

    // 已唤醒：每说一句都续期
    this.awakeAt = now;
    const intent: Intent = VoiceParser.parse(text);
    if (intent.isCommand()) {
      return new VoiceReply(this.state, VoiceParser.describe(intent), intent, false);
    }
    return new VoiceReply(this.state, '没听懂，可以说「打开主灯」「空调调到 24 度」。', intent, false);
  }

  /** 极简中文指令解析 */
  static parse(text: string): Intent {
    const target: string = VoiceParser.findTarget(text);
    const num: number = VoiceParser.firstNumber(text);

    if (text.includes('亮度')) {
      return new Intent(IntentKind.SET_BRIGHT, target, num);
    }
    if (text.includes('温度') || text.includes('调到') || text.includes('度')) {
      if (num >= 0) {
        return new Intent(IntentKind.SET_TEMP, target, num);
      }
    }
    if (VoiceParser.hasAny(text, ['关掉', '关闭', '关上', '关灯', '关'])) {
      return new Intent(IntentKind.TURN_OFF, target, -1);
    }
    if (VoiceParser.hasAny(text, ['打开', '开启', '开'])) {
      return new Intent(IntentKind.TURN_ON, target, -1);
    }
    return new Intent(IntentKind.UNKNOWN, target, -1);
  }

  private static describe(intent: Intent): string {
    const t: string = intent.target.length > 0 ? intent.target : '设备';
    switch (intent.kind) {
      case IntentKind.TURN_ON:
        return `好，打开${t}。`;
      case IntentKind.TURN_OFF:
        return `好，关闭${t}。`;
      case IntentKind.SET_BRIGHT:
        return `好，把${t}亮度调到 ${intent.value}%。`;
      case IntentKind.SET_TEMP:
        return `好，把${t}温度调到 ${intent.value} 度。`;
      default:
        return '没听懂。';
    }
  }

  static findTarget(text: string): string {
    if (text.includes('空调')) {
      return '空调';
    }
    if (text.includes('风扇')) {
      return '风扇';
    }
    if (text.includes('窗帘')) {
      return '窗帘';
    }
    if (text.includes('插座')) {
      return '插座';
    }
    if (text.includes('灯')) {
      return '灯';
    }
    return '';
  }

  /** 取出第一个数字，支持阿拉伯数字与中文数字（十六 / 二十四 / 百分之三十） */
  static firstNumber(text: string): number {
    // 1) 阿拉伯数字
    let buf: string = '';
    for (let i = 0; i < text.length; i++) {
      const ch: string = text.charAt(i);
      if (ch >= '0' && ch <= '9') {
        buf += ch;
      } else if (buf.length > 0) {
        break;
      }
    }
    if (buf.length > 0) {
      return parseInt(buf, 10);
    }

    // 2) “百分之X” 只取百分号后面的部分
    let body: string = text;
    const pct: number = text.indexOf('百分之');
    if (pct >= 0) {
      body = text.substring(pct + 3);
    }

    // 3) 中文数字
    const digits: Map<string, number> = new Map<string, number>();
    digits.set('零', 0);
    digits.set('一', 1);
    digits.set('二', 2);
    digits.set('两', 2);
    digits.set('三', 3);
    digits.set('四', 4);
    digits.set('五', 5);
    digits.set('六', 6);
    digits.set('七', 7);
    digits.set('八', 8);
    digits.set('九', 9);

    let total: number = -1;
    let cur: number = -1;
    for (let i = 0; i < body.length; i++) {
      const ch: string = body.charAt(i);
      const d: number | undefined = digits.get(ch);
      if (d !== undefined) {
        cur = d;
        continue;
      }
      if (ch === '十' || ch === '百') {
        const unit: number = ch === '十' ? 10 : 100;
        if (cur < 0) {
          cur = 1;
        }
        total = (total < 0 ? 0 : total) + cur * unit;
        cur = -1;
        continue;
      }
      if (cur >= 0) {
        total = (total < 0 ? 0 : total) + cur;
        cur = -1;
      }
    }
    if (cur >= 0) {
      total = (total < 0 ? 0 : total) + cur;
    }
    return total;
  }

  static hasAny(text: string, words: string[]): boolean {
    for (const w of words) {
      if (text.includes(w)) {
        return true;
      }
    }
    return false;
  }

  /** 统计 word 在 text 中出现的次数（不重叠） */
  static countOf(text: string, word: string): number {
    let count: number = 0;
    let idx: number = text.indexOf(word);
    while (idx >= 0) {
      count++;
      idx = text.indexOf(word, idx + word.length);
    }
    return count;
  }
}
