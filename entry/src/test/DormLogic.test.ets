import { describe, it, expect } from '@ohos/hypium';
import { CommonConstants } from '../main/ets/common/constants/CommonConstants';
import { Device } from '../main/ets/model/Device';
import { Action, CompareOp, Condition, EnvSnapshot, MetricType, Rule, RuleLogic } from '../main/ets/model/Rule';
import { RuleEngine } from '../main/ets/viewmodel/RuleEngine';
import { IntentKind, VoiceParser, VoiceState } from '../main/ets/viewmodel/VoiceParser';

/** 取设备，找不到直接让用例失败，避免到处写可选链 */
function dev(list: Device[], id: string): Device {
  const d: Device | undefined = RuleEngine.findDevice(list, id);
  if (d === undefined) {
    throw new Error('测试数据缺少设备 ' + id);
  }
  return d;
}

function env(t: number, h: number, lx: number, person: number): EnvSnapshot {
  return new EnvSnapshot(t, h, lx, person);
}

/**
 * 智宿核心逻辑单元测试。
 * 全部是对本人负责模块的纯逻辑打桩测试：不依赖设备、不依赖 UI，
 * 用构造的 Mock 输入（时间戳、环境快照、设备清单）验证输出。
 */
export default function dormLogicTest() {
  // ============================================================ 语音
  describe('VoiceParser 正常场景', () => {
    it('分两句连喊两次「洛茜」完成唤醒', 0, () => {
      const vp: VoiceParser = new VoiceParser();
      const t0: number = 1000000;
      const first = vp.hear('洛茜', t0);
      expect(first.state).assertEqual(VoiceState.SLEEPING);
      const second = vp.hear('洛茜', t0 + 2000);
      expect(second.state).assertEqual(VoiceState.AWAKE);
      expect(second.woke).assertTrue();
      expect(second.reply).assertEqual('我在，请说指令。');
    });

    it('唤醒后「打开主灯」解析为开灯意图', 0, () => {
      const vp: VoiceParser = new VoiceParser();
      const t0: number = 1000000;
      vp.hear('洛茜', t0);
      vp.hear('洛茜', t0 + 1000);
      const r = vp.hear('打开主灯', t0 + 2000);
      expect(r.intent.kind).assertEqual(IntentKind.TURN_ON);
      expect(r.intent.target).assertEqual('灯');
    });

    it('「空调调到 24 度」解析出 24', 0, () => {
      const vp: VoiceParser = new VoiceParser();
      const t0: number = 1000000;
      vp.hear('洛茜', t0);
      vp.hear('洛茜', t0 + 1000);
      const r = vp.hear('空调调到 24 度', t0 + 2000);
      expect(r.intent.kind).assertEqual(IntentKind.SET_TEMP);
      expect(r.intent.value).assertEqual(24);
    });

    it('「把灯亮度调到 30」解析为亮度意图', 0, () => {
      const vp: VoiceParser = new VoiceParser();
      const t0: number = 1000000;
      vp.hear('洛茜', t0);
      vp.hear('洛茜', t0 + 1000);
      const r = vp.hear('把灯亮度调到 30', t0 + 2000);
      expect(r.intent.kind).assertEqual(IntentKind.SET_BRIGHT);
      expect(r.intent.value).assertEqual(30);
    });
  });

  describe('VoiceParser 边界场景', () => {
    it('一句话连喊两次「洛茜洛茜」直接唤醒', 0, () => {
      const vp: VoiceParser = new VoiceParser();
      const r = vp.hear('洛茜洛茜', 1000000);
      expect(r.state).assertEqual(VoiceState.AWAKE);
      expect(r.woke).assertTrue();
    });

    it('两次呼唤间隔超过时间窗则重新计数', 0, () => {
      const vp: VoiceParser = new VoiceParser();
      const t0: number = 1000000;
      vp.hear('洛茜', t0);
      const r = vp.hear('洛茜', t0 + CommonConstants.WAKE_WINDOW_MS + 1000);
      expect(r.state).assertEqual(VoiceState.SLEEPING);
      expect(vp.remaining()).assertEqual(1);
    });

    it('唤醒后超时自动休眠，且不执行该句', 0, () => {
      const vp: VoiceParser = new VoiceParser();
      const t0: number = 1000000;
      vp.hear('洛茜', t0);
      vp.hear('洛茜', t0 + 1000);
      expect(vp.getState()).assertEqual(VoiceState.AWAKE);
      const r = vp.hear('打开主灯', t0 + 1000 + CommonConstants.LISTEN_TIMEOUT_MS + 500);
      expect(r.state).assertEqual(VoiceState.SLEEPING);
      expect(r.intent.isCommand()).assertFalse();
    });
  });

  describe('VoiceParser 异常场景', () => {
    it('未唤醒时说出指令不应执行', 0, () => {
      const vp: VoiceParser = new VoiceParser();
      const r = vp.hear('打开主灯', 1000000);
      expect(r.state).assertEqual(VoiceState.SLEEPING);
      expect(r.intent.isCommand()).assertFalse();
    });

    it('无法识别的话归为 UNKNOWN', 0, () => {
      const vp: VoiceParser = new VoiceParser();
      const t0: number = 1000000;
      vp.hear('洛茜', t0);
      vp.hear('洛茜', t0 + 1000);
      const r = vp.hear('今天天气怎么样', t0 + 2000);
      expect(r.intent.kind).assertEqual(IntentKind.UNKNOWN);
      expect(r.intent.isCommand()).assertFalse();
    });

    it('空输入不改变状态、不产生指令', 0, () => {
      const vp: VoiceParser = new VoiceParser();
      const r = vp.hear('   ', 1000000);
      expect(r.state).assertEqual(VoiceState.SLEEPING);
      expect(r.intent.isCommand()).assertFalse();
    });
  });

  // ============================================================ 规则
  describe('RuleEngine 正常场景', () => {
    it('30℃ 且有人触发「高温自动开空调」，目标温度 24', 0, () => {
      const devices: Device[] = Device.seed();
      const results = RuleEngine.run(Rule.seed(), devices, env(30, 55, 300, 1));
      const ac: Device = dev(devices, 'd3');
      expect(ac.isOn).assertTrue();
      expect(ac.temperature).assertEqual(24);
      expect(results.length > 0).assertTrue();
    });

    it('无人触发「人走关灯」，两盏灯都关', 0, () => {
      const devices: Device[] = Device.seed();
      dev(devices, 'd1').isOn = true;
      dev(devices, 'd2').isOn = true;
      RuleEngine.run(Rule.seed(), devices, env(26, 55, 300, 0));
      expect(dev(devices, 'd1').isOn).assertFalse();
      expect(dev(devices, 'd2').isOn).assertFalse();
    });

    it('按时间顺序回放多次环境变化，状态可累积', 0, () => {
      const devices: Device[] = Device.seed();
      const rules: Rule[] = Rule.seed();
      RuleEngine.run(rules, devices, env(25, 55, 400, 1));
      RuleEngine.run(rules, devices, env(31, 55, 400, 1));
      RuleEngine.run(rules, devices, env(27, 55, 90, 1));
      expect(dev(devices, 'd3').isOn).assertTrue();
      expect(dev(devices, 'd1').isOn).assertTrue();
    });
  });

  describe('RuleEngine 边界场景', () => {
    it('温度正好 28℃ 不触发，29℃ 才触发（条件为严格大于）', 0, () => {
      const d1: Device[] = Device.seed();
      const r1 = RuleEngine.run(Rule.seed(), d1, env(28, 55, 300, 1));
      let hit: boolean = false;
      for (const x of r1) {
        if (x.ruleName === '高温自动开空调') {
          hit = true;
        }
      }
      expect(hit).assertFalse();

      const d2: Device[] = Device.seed();
      RuleEngine.run(Rule.seed(), d2, env(29, 55, 300, 1));
      expect(dev(d2, 'd3').isOn).assertTrue();
    });

    it('光照 120 不触发，119 触发且亮度设为 70', 0, () => {
      const d1: Device[] = Device.seed();
      const r1 = RuleEngine.run(Rule.seed(), d1, env(26, 55, 120, 1));
      let hit: boolean = false;
      for (const x of r1) {
        if (x.ruleName === '天黑有人自动开主灯') {
          hit = true;
        }
      }
      expect(hit).assertFalse();

      const d2: Device[] = Device.seed();
      dev(d2, 'd1').isOn = false;
      RuleEngine.run(Rule.seed(), d2, env(26, 55, 119, 1));
      expect(dev(d2, 'd1').isOn).assertTrue();
      expect(dev(d2, 'd1').brightness).assertEqual(70);
    });

    it('规则 enabled 为 false 时不参与求值', 0, () => {
      const devices: Device[] = Device.seed();
      const rules: Rule[] = Rule.seed();
      rules[0].enabled = false;
      const results = RuleEngine.run(rules, devices, env(31, 55, 300, 1));
      let hit: boolean = false;
      for (const x of results) {
        if (x.ruleName === '高温自动开空调') {
          hit = true;
        }
      }
      expect(hit).assertFalse();
      expect(dev(devices, 'd3').isOn).assertFalse();
    });

    it('OR 逻辑：任一条件成立即触发', 0, () => {
      const devices: Device[] = Device.seed();
      const orRule: Rule = new Rule('rx', 'OR 测试', RuleLogic.OR,
        [new Condition(MetricType.TEMPERATURE, CompareOp.GT, 40),
          new Condition(MetricType.PRESENCE, CompareOp.EQ, 1)],
        [new Action('d4', true)]);
      RuleEngine.run([orRule], devices, env(26, 55, 300, 1));
      expect(dev(devices, 'd4').isOn).assertTrue();
    });
  });

  describe('RuleEngine 异常场景', () => {
    it('设备离线时动作被跳过并记录，设备状态不变', 0, () => {
      const devices: Device[] = Device.seed();
      const ac: Device = dev(devices, 'd3');
      ac.online = false;
      const results = RuleEngine.run(Rule.seed(), devices, env(31, 55, 300, 1));
      let skippedCount: number = 0;
      for (const r of results) {
        if (r.ruleName === '高温自动开空调') {
          skippedCount = r.skipped.length;
        }
      }
      expect(skippedCount > 0).assertTrue();
      expect(ac.isOn).assertFalse();
    });

    it('规则引用不存在的设备时被跳过，不抛异常', 0, () => {
      const devices: Device[] = Device.seed();
      const badRule: Rule = new Rule('rbad', '坏规则', RuleLogic.AND,
        [new Condition(MetricType.PRESENCE, CompareOp.EQ, 1)],
        [new Action('not-exist', true)]);
      const results = RuleEngine.run([badRule], devices, env(26, 55, 300, 1));
      expect(results.length).assertEqual(1);
      expect(results[0].skipped.length > 0).assertTrue();
    });

    it('条件为空的规则不会误触发', 0, () => {
      const devices: Device[] = Device.seed();
      const emptyRule: Rule = new Rule('rempty', '空条件', RuleLogic.AND, [], [new Action('d4', true)]);
      const results = RuleEngine.run([emptyRule], devices, env(26, 55, 300, 1));
      expect(results.length).assertEqual(0);
      expect(dev(devices, 'd4').isOn).assertFalse();
    });
  });
}
