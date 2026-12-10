/**
 * 规则模型。
 * 一条规则 = 若干条件 + 条件间的与/或 + 若干动作。
 * 这是主题三「规则编排」的核心数据结构。
 */
export enum MetricType {
  TEMPERATURE = 'temperature',
  HUMIDITY = 'humidity',
  BRIGHTNESS = 'brightness',
  PRESENCE = 'presence'
}

export enum CompareOp {
  GT = 'gt',
  GE = 'ge',
  LT = 'lt',
  LE = 'le',
  EQ = 'eq'
}

export enum RuleLogic {
  AND = 'and',
  OR = 'or'
}

/** 环境快照：规则求值时的输入 */
export class EnvSnapshot {
  /** 室温 ℃ */
  temperature: number;
  /** 湿度 % */
  humidity: number;
  /** 光照 lux */
  brightness: number;
  /** 1 = 有人，0 = 无人 */
  presence: number;

  constructor(temperature: number, humidity: number, brightness: number, presence: number) {
    this.temperature = temperature;
    this.humidity = humidity;
    this.brightness = brightness;
    this.presence = presence;
  }
}

/** 单个条件，例如「温度 > 28」 */
export class Condition {
  metric: MetricType;
  op: CompareOp;
  value: number;

  constructor(metric: MetricType, op: CompareOp, value: number) {
    this.metric = metric;
    this.op = op;
    this.value = value;
  }

  /** 取出该条件对应的实测值 */
  actual(env: EnvSnapshot): number {
    switch (this.metric) {
      case MetricType.TEMPERATURE:
        return env.temperature;
      case MetricType.HUMIDITY:
        return env.humidity;
      case MetricType.BRIGHTNESS:
        return env.brightness;
      case MetricType.PRESENCE:
        return env.presence;
      default:
        return 0;
    }
  }

  evaluate(env: EnvSnapshot): boolean {
    const a: number = this.actual(env);
    switch (this.op) {
      case CompareOp.GT:
        return a > this.value;
      case CompareOp.GE:
        return a >= this.value;
      case CompareOp.LT:
        return a < this.value;
      case CompareOp.LE:
        return a <= this.value;
      case CompareOp.EQ:
        return a === this.value;
      default:
        return false;
    }
  }

  metricLabel(): string {
    switch (this.metric) {
      case MetricType.TEMPERATURE:
        return '温度';
      case MetricType.HUMIDITY:
        return '湿度';
      case MetricType.BRIGHTNESS:
        return '光照';
      case MetricType.PRESENCE:
        return '有人';
      default:
        return '?';
    }
  }

  opLabel(): string {
    switch (this.op) {
      case CompareOp.GT:
        return '>';
      case CompareOp.GE:
        return '≥';
      case CompareOp.LT:
        return '<';
      case CompareOp.LE:
        return '≤';
      case CompareOp.EQ:
        return '=';
      default:
        return '?';
    }
  }

  /** 人读的条件描述 */
  label(): string {
    if (this.metric === MetricType.PRESENCE) {
      return this.value >= 1 ? '有人在场' : '无人在场';
    }
    return `${this.metricLabel()} ${this.opLabel()} ${this.value}`;
  }
}

/** 单个动作：把某台设备设成什么状态 */
export class Action {
  deviceId: string;
  turnOn: boolean;
  /** -1 表示不改亮度 */
  brightness: number;
  /** -1 表示不改温度 */
  temperature: number;

  constructor(deviceId: string, turnOn: boolean, brightness: number = -1, temperature: number = -1) {
    this.deviceId = deviceId;
    this.turnOn = turnOn;
    this.brightness = brightness;
    this.temperature = temperature;
  }

  label(deviceName: string): string {
    const parts: string[] = [];
    parts.push(this.turnOn ? `打开${deviceName}` : `关闭${deviceName}`);
    if (this.brightness >= 0) {
      parts.push(`亮度 ${this.brightness}%`);
    }
    if (this.temperature > 0) {
      parts.push(`温度 ${this.temperature}℃`);
    }
    return parts.join('，');
  }
}

/** 一条完整规则 */
export class Rule {
  id: string;
  name: string;
  enabled: boolean;
  logic: RuleLogic;
  conditions: Condition[];
  actions: Action[];

  constructor(id: string, name: string, logic: RuleLogic,
              conditions: Condition[], actions: Action[], enabled: boolean = true) {
    this.id = id;
    this.name = name;
    this.logic = logic;
    this.conditions = conditions;
    this.actions = actions;
    this.enabled = enabled;
  }

  /** 条件是否成立 */
  match(env: EnvSnapshot): boolean {
    if (this.conditions.length === 0) {
      return false;
    }
    if (this.logic === RuleLogic.AND) {
      for (const c of this.conditions) {
        if (!c.evaluate(env)) {
          return false;
        }
      }
      return true;
    }
    for (const c of this.conditions) {
      if (c.evaluate(env)) {
        return true;
      }
    }
    return false;
  }

  /** 人读的规则描述，例如「温度 > 28 且 有人在场 → 打开空调」 */
  label(): string {
    const conds: string[] = [];
    for (const c of this.conditions) {
      conds.push(c.label());
    }
    const joiner: string = this.logic === RuleLogic.AND ? ' 且 ' : ' 或 ';
    return `${conds.join(joiner)} → ${this.actions.length} 个动作`;
  }

  /** 默认规则清单（首次启动时写入本地） */
  static seed(): Rule[] {
    return [
      new Rule('r1', '高温自动开空调', RuleLogic.AND,
        [new Condition(MetricType.TEMPERATURE, CompareOp.GT, 28),
         new Condition(MetricType.PRESENCE, CompareOp.EQ, 1)],
        [new Action('d3', true, -1, 24)]),
      new Rule('r2', '人走关灯', RuleLogic.AND,
        [new Condition(MetricType.PRESENCE, CompareOp.EQ, 0)],
        [new Action('d1', false), new Action('d2', false)]),
      new Rule('r3', '天黑有人自动开主灯', RuleLogic.AND,
        [new Condition(MetricType.BRIGHTNESS, CompareOp.LT, 120),
         new Condition(MetricType.PRESENCE, CompareOp.EQ, 1)],
        [new Action('d1', true, 70)])
    ];
  }
}
