import { Device } from '../model/Device';
import { Action, EnvSnapshot, Rule } from '../model/Rule';

/** 一次规则触发的结果，用于写执行日志 */
export class EngineResult {
  ruleId: string;
  ruleName: string;
  /** 成功的动作描述 */
  applied: string[];
  /** 因设备离线而跳过的动作描述 */
  skipped: string[];

  constructor(ruleId: string, ruleName: string, applied: string[], skipped: string[]) {
    this.ruleId = ruleId;
    this.ruleName = ruleName;
    this.applied = applied;
    this.skipped = skipped;
  }

  hasEffect(): boolean {
    return this.applied.length > 0 || this.skipped.length > 0;
  }

  /** 一行日志文本 */
  toLog(): string {
    const parts: string[] = [`[规则] ${this.ruleName}`];
    if (this.applied.length > 0) {
      parts.push('执行：' + this.applied.join('、'));
    }
    if (this.skipped.length > 0) {
      parts.push('跳过：' + this.skipped.join('、'));
    }
    return parts.join(' | ');
  }
}

/**
 * 规则引擎：纯逻辑，不碰界面。
 * 输入 规则集 + 当前设备快照 + 环境快照，输出触发记录，并把动作真正写到设备上。
 */
export class RuleEngine {
  /** 对每条启用的规则求值，命中就执行动作 */
  static run(rules: Rule[], devices: Device[], env: EnvSnapshot): EngineResult[] {
    const results: EngineResult[] = [];
    for (const rule of rules) {
      if (!rule.enabled) {
        continue;
      }
      if (!rule.match(env)) {
        continue;
      }
      const applied: string[] = [];
      const skipped: string[] = [];
      for (const act of rule.actions) {
        const dev: Device | undefined = RuleEngine.findDevice(devices, act.deviceId);
        if (dev === undefined) {
          skipped.push('设备不存在');
          continue;
        }
        if (!dev.online) {
          skipped.push(`${dev.name}（离线）`);
          continue;
        }
        RuleEngine.applyAction(dev, act);
        applied.push(act.label(dev.name));
      }
      const res: EngineResult = new EngineResult(rule.id, rule.name, applied, skipped);
      if (res.hasEffect()) {
        results.push(res);
      }
    }
    return results;
  }

  /** 把一条动作写到设备上 */
  static applyAction(dev: Device, act: Action): void {
    dev.isOn = act.turnOn;
    if (act.brightness >= 0) {
      dev.brightness = RuleEngine.clamp(act.brightness, 0, 100);
    }
    if (act.temperature > 0) {
      dev.temperature = RuleEngine.clamp(act.temperature, 16, 30);
    }
  }

  static findDevice(devices: Device[], id: string): Device | undefined {
    for (const d of devices) {
      if (d.id === id) {
        return d;
      }
    }
    return undefined;
  }

  static clamp(v: number, lo: number, hi: number): number {
    if (v < lo) {
      return lo;
    }
    if (v > hi) {
      return hi;
    }
    return v;
  }
}
