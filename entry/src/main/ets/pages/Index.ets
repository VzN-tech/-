import { common } from '@kit.AbilityKit';
import { CommonConstants } from '../common/constants/CommonConstants';
import { StyleConstants } from '../common/constants/StyleConstants';
import { Device } from '../model/Device';
import { EnvSnapshot, Rule } from '../model/Rule';
import { DeviceCard } from '../view/DeviceCard';
import { DeviceStore } from '../viewmodel/DeviceStore';
import { RoomSync, SyncResult } from '../viewmodel/RoomSync';
import { VoiceRecognizer } from '../viewmodel/VoiceRecognizer';
import { EngineResult, RuleEngine } from '../viewmodel/RuleEngine';
import { Intent, IntentKind, VoiceParser, VoiceReply, VoiceState } from '../viewmodel/VoiceParser';

/**
 * 智宿主页面：设备面板 + 洛茜语音 + 环境模拟 + 规则执行 + 执行日志。
 */
@Entry
@Component
struct Index {
  @State devices: Device[] = [];
  @State rules: Rule[] = [];
  @State logs: string[] = [];

  @State utterance: string = '';
  @State butlerReply: string = '连喊两声「洛茜」唤醒我。';
  @State awake: boolean = false;
  @State wakeHint: string = '';

  @State envTemp: number = CommonConstants.DEFAULT_TEMPERATURE;
  @State envHumidity: number = CommonConstants.DEFAULT_HUMIDITY;
  @State envLight: number = CommonConstants.DEFAULT_LIGHT;
  @State hasPerson: boolean = true;

  @State roomUrl: string = CommonConstants.ROOM_URL;
  @State syncTip: string = '未同步';
  @State asrRecording: boolean = false;

  private parser: VoiceParser = new VoiceParser();
  private heartbeat: number = -1;
  private recognizer: VoiceRecognizer | null = null;
  private voiceTimer: number = -1;

  aboutToAppear(): void {
    this.rules = Rule.seed();
    this.loadAll();
    // 每 10 秒向虚拟房间推一次心跳，房间据此判断是否在线
    this.heartbeat = setInterval(() => {
      this.syncRoom();
    }, 10000);
    // 每 2 秒从电脑端取一次语音指令
    this.voiceTimer = setInterval(() => {
      this.pullVoice();
    }, 2000);
  }

  async loadAll(): Promise<void> {
    const ctx: common.UIAbilityContext = getContext(this) as common.UIAbilityContext;
    try {
      this.devices = await DeviceStore.loadDevices(ctx);
      this.logs = await DeviceStore.loadLogs(ctx);
    } catch (e) {
      this.devices = Device.seed();
    }
  }

  async persist(): Promise<void> {
    const ctx: common.UIAbilityContext = getContext(this) as common.UIAbilityContext;
    try {
      await DeviceStore.saveDevices(ctx, this.devices);
      await DeviceStore.saveLogs(ctx, this.logs);
    } catch (e) {
      // 持久化失败不影响当前界面，写日志提示
      this.pushLog('[存储] 保存失败，请检查设备存储');
    }
  }

  snapshot(): EnvSnapshot {
    return new EnvSnapshot(this.envTemp, this.envHumidity, this.envLight, this.hasPerson ? 1 : 0);
  }

  pushLog(text: string): void {
    const stamp: string = new Date().toTimeString().substring(0, 8);
    const next: string[] = [];
    next.push(`[${stamp}] ${text}`);
    for (const l of this.logs) {
      next.push(l);
    }
    this.logs = next.slice(0, CommonConstants.MAX_LOGS);
  }

  /** 把当前状态推送到虚拟房间 */
  async syncRoom(): Promise<void> {
    const r: SyncResult = await RoomSync.push(this.roomUrl, this.devices, this.snapshot());
    if (r === SyncResult.OK) {
      this.syncTip = '已同步 ' + new Date().toTimeString().substring(0, 8);
    } else if (r === SyncResult.NO_URL) {
      this.syncTip = '请先填写房间地址';
    } else {
      this.syncTip = '同步失败，检查地址或网络';
    }
  }
  /** 语音识别结果走与文字输入完全相同的处理链路 */
  onVoiceText(text: string): void {
    if (text.length === 0) {
      return;
    }
    this.utterance = text;
    this.onHear();
  }

  /** 轮询电脑端识别出的语音指令并执行 */
  async pullVoice(): Promise<void> {
    const text: string = await RoomSync.pullVoice(this.roomUrl);
    if (text.length > 0) {
      this.onVoiceText(text);
    }
  }
  /** 点一次开始录音，再点一次结束并等结果 */
  async toggleMic(): Promise<void> {
    const ctx: common.UIAbilityContext = getContext(this) as common.UIAbilityContext;
    if (this.recognizer === null) {
      const granted: boolean = await VoiceRecognizer.requestMic(ctx);
      if (!granted) {
        this.butlerReply = '没有麦克风权限，请用文字输入。';
        return;
      }
      const r: VoiceRecognizer = new VoiceRecognizer(
        (t: string, fin: boolean) => {
          this.utterance = t;
          if (fin) {
            this.onVoiceText(t);
          }
        },
        (msg: string) => {
          this.butlerReply = '识别失败：' + msg;
          this.asrRecording = false;
        }
      );
      const ok: boolean = await r.init();
      if (!ok) {
        this.butlerReply = '此设备没有语音引擎，请用文字输入。';
        return;
      }
      this.recognizer = r;
    }
    if (this.asrRecording) {
      this.recognizer.stop();
      this.asrRecording = false;
      this.butlerReply = '正在识别…';
    } else {
      const started: boolean = this.recognizer.start();
      this.asrRecording = started;
      this.butlerReply = started ? '正在听，说完再点一次。' : '启动录音失败';
    }
  }
  /** 洛茜听到一句话：先过唤醒逻辑，命中指令再执行 */
  onHear(): void {
    const text: string = this.utterance.trim();
    if (text.length === 0) {
      return;
    }
    const reply: VoiceReply = this.parser.hear(text, Date.now());
    this.awake = reply.state === VoiceState.AWAKE;
    this.wakeHint = this.awake ? '' : `还需 ${this.parser.remaining()} 次呼唤`;
    this.pushLog(`[洛茜] 「${text}」→ ${reply.reply}`);

    let result: string = '';
    if (reply.intent.isCommand()) {
      result = this.applyIntent(reply.intent);
      this.pushLog(`[执行] ${result}`);
    }
    this.butlerReply = result.length > 0 ? `${reply.reply}${result}` : reply.reply;
    this.utterance = '';
    this.persist();
    this.syncRoom();
  }

  /** 把意图落到具体设备上 */
  applyIntent(intent: Intent): string {
    const dev: Device | undefined = this.findByKeyword(intent.target);
    if (dev === undefined) {
      return `没有找到「${intent.target}」，可以说「打开主灯」。`;
    }
    if (!dev.online) {
      return `${dev.name} 当前离线，指令未生效。`;
    }
    switch (intent.kind) {
      case IntentKind.TURN_ON:
        dev.isOn = true;
        break;
      case IntentKind.TURN_OFF:
        dev.isOn = false;
        break;
      case IntentKind.SET_BRIGHT:
        dev.isOn = true;
        dev.brightness = RuleEngine.clamp(intent.value, 0, 100);
        break;
      case IntentKind.SET_TEMP:
        dev.isOn = true;
        dev.temperature = RuleEngine.clamp(intent.value, 16, 30);
        break;
      default:
        return '没听懂这条指令。';
    }
    this.devices = this.devices.slice();
    return `${dev.name} 已${dev.isOn ? '开启' : '关闭'}。`;
  }

  findByKeyword(kw: string): Device | undefined {
    if (kw.length === 0) {
      return undefined;
    }
    for (const d of this.devices) {
      if (d.name.includes(kw) || d.typeLabel() === kw) {
        return d;
      }
    }
    return undefined;
  }

  /** 手动触发一次规则求值 */
  runRules(): void {
    const results: EngineResult[] = RuleEngine.run(this.rules, this.devices, this.snapshot());
    if (results.length === 0) {
      this.pushLog('[规则] 当前环境未触发任何规则');
      this.butlerReply = '当前环境没有规则被触发。';
    } else {
      for (const r of results) {
        this.pushLog(r.toLog());
      }
      this.butlerReply = `触发 ${results.length} 条规则。`;
    }
    this.devices = this.devices.slice();
    this.persist();
    this.syncRoom();
  }

  onToggle(index: number, v: boolean): void {
    if (index < 0 || index >= this.devices.length) {
      return;
    }
    this.devices[index].isOn = v;
    this.pushLog(`[手动] ${this.devices[index].name} → ${v ? '开' : '关'}`);
    this.devices = this.devices.slice();
    this.persist();
    this.syncRoom();
  }

  onBrightness(index: number, v: number): void {
    if (index < 0 || index >= this.devices.length) {
      return;
    }
    this.devices[index].brightness = Math.round(v);
    this.devices = this.devices.slice();
    this.syncRoom();
  }

  onTempStep(index: number, delta: number): void {
    if (index < 0 || index >= this.devices.length) {
      return;
    }
    const d: Device = this.devices[index];
    d.temperature = RuleEngine.clamp(d.temperature + delta, 16, 30);
    this.devices = this.devices.slice();
    this.persist();
    this.syncRoom();
  }

  @Builder
  butlerCard() {
    Column() {
      Row() {
        Text('洛茜')
          .fontSize(StyleConstants.FONT_L)
          .fontWeight(FontWeight.Medium)
          .fontColor(StyleConstants.TEXT_PRIMARY)
        Text(this.awake ? '已唤醒' : '休眠中')
          .fontSize(StyleConstants.FONT_XS)
          .fontColor(this.awake ? StyleConstants.SUCCESS : StyleConstants.TEXT_SECONDARY)
          .margin({ left: 8 })
        Blank()
        Text(`连喊 ${CommonConstants.WAKE_TIMES} 次唤醒`)
          .fontSize(StyleConstants.FONT_XS)
          .fontColor(StyleConstants.TEXT_SECONDARY)
      }
      .width('100%')

      Text(this.butlerReply)
        .fontSize(StyleConstants.FONT_S)
        .fontColor(StyleConstants.ACCENT)
        .width('100%')
        .margin({ top: 8 })

      Row() {
        TextInput({ placeholder: '对洛茜说…（如：洛茜洛茜）', text: this.utterance })
          .layoutWeight(1)
          .height(40)
          .fontSize(StyleConstants.FONT_S)
          .backgroundColor('#F2F4F7')
          .borderRadius(10)
          .onChange((v: string) => {
            this.utterance = v;
          })
          .onSubmit(() => {
            this.onHear();
          })
        Button(this.asrRecording ? '停' : '语')
          .height(40)
          .width(52)
          .fontSize(StyleConstants.FONT_S)
          .backgroundColor(this.asrRecording ? StyleConstants.DANGER : StyleConstants.ACCENT_SOFT)
          .fontColor(this.asrRecording ? StyleConstants.TEXT_INVERSE : StyleConstants.ACCENT)
          .margin({ left: 8 })
          .onClick(() => {
            this.toggleMic();
          })
        Button('说')
          .height(40)
          .width(56)
          .fontSize(StyleConstants.FONT_S)
          .backgroundColor(StyleConstants.ACCENT)
          .margin({ left: 8 })
          .onClick(() => {
            this.onHear();
          })
      }
      .width('100%')
      .margin({ top: 10 })

      if (this.wakeHint.length > 0) {
        Text(this.wakeHint)
          .fontSize(StyleConstants.FONT_XS)
          .fontColor(StyleConstants.TEXT_SECONDARY)
          .width('100%')
          .margin({ top: 6 })
      }
    }
    .width('100%')
    .padding(StyleConstants.CARD_PADDING)
    .backgroundColor(StyleConstants.CARD_BG)
    .borderRadius(StyleConstants.CARD_RADIUS)
    .margin({ bottom: StyleConstants.CARD_GAP })
    .alignItems(HorizontalAlign.Start)
  }

  @Builder
  envCard() {
    Column() {
      Row() {
        Text('环境模拟')
          .fontSize(StyleConstants.FONT_L)
          .fontWeight(FontWeight.Medium)
          .fontColor(StyleConstants.TEXT_PRIMARY)
        Blank()
        Button('运行规则')
          .height(32)
          .fontSize(StyleConstants.FONT_S)
          .backgroundColor(StyleConstants.ACCENT_SOFT)
          .fontColor(StyleConstants.ACCENT)
          .onClick(() => {
            this.runRules();
          })
      }
      .width('100%')

      Row() {
        Text('温度')
          .fontSize(StyleConstants.FONT_S)
          .fontColor(StyleConstants.TEXT_SECONDARY)
          .width(56)
        Slider({ value: this.envTemp, min: 16, max: 35, step: 1 })
          .layoutWeight(1)
          .selectedColor(StyleConstants.ACCENT)
          .onChange((v: number) => {
            this.envTemp = Math.round(v);
          })
        Text(`${this.envTemp}℃`)
          .fontSize(StyleConstants.FONT_S)
          .fontColor(StyleConstants.TEXT_PRIMARY)
          .width(52)
          .textAlign(TextAlign.End)
      }
      .width('100%')
      .margin({ top: 10 })
      .alignItems(VerticalAlign.Center)

      Row() {
        Text('光照')
          .fontSize(StyleConstants.FONT_S)
          .fontColor(StyleConstants.TEXT_SECONDARY)
          .width(56)
        Slider({ value: this.envLight, min: 0, max: 600, step: 10 })
          .layoutWeight(1)
          .selectedColor(StyleConstants.ACCENT)
          .onChange((v: number) => {
            this.envLight = Math.round(v);
          })
        Text(`${this.envLight}lx`)
          .fontSize(StyleConstants.FONT_S)
          .fontColor(StyleConstants.TEXT_PRIMARY)
          .width(52)
          .textAlign(TextAlign.End)
      }
      .width('100%')
      .margin({ top: 6 })
      .alignItems(VerticalAlign.Center)

      Row() {
        Text('宿舍里有人')
          .fontSize(StyleConstants.FONT_S)
          .fontColor(StyleConstants.TEXT_PRIMARY)
          .layoutWeight(1)
        Toggle({ type: ToggleType.Switch, isOn: this.hasPerson })
          .selectedColor(StyleConstants.ACCENT)
          .onChange((v: boolean) => {
            this.hasPerson = v;
          })
      }
      .width('100%')
      .margin({ top: 6 })
      .alignItems(VerticalAlign.Center)
    }
    .width('100%')
    .padding(StyleConstants.CARD_PADDING)
    .backgroundColor(StyleConstants.CARD_BG)
    .borderRadius(StyleConstants.CARD_RADIUS)
    .margin({ bottom: StyleConstants.CARD_GAP })
    .alignItems(HorizontalAlign.Start)
  }

  @Builder
  logCard() {
    Column() {
      Text('执行日志')
        .fontSize(StyleConstants.FONT_L)
        .fontWeight(FontWeight.Medium)
        .fontColor(StyleConstants.TEXT_PRIMARY)
        .width('100%')

      if (this.logs.length === 0) {
        Text('暂无日志')
          .fontSize(StyleConstants.FONT_S)
          .fontColor(StyleConstants.TEXT_SECONDARY)
          .width('100%')
          .margin({ top: 8 })
      } else {
        ForEach(this.logs.slice(0, 8), (item: string, index: number) => {
          Text(item)
            .fontSize(StyleConstants.FONT_XS)
            .fontColor(StyleConstants.TEXT_SECONDARY)
            .width('100%')
            .margin({ top: 6 })
        }, (item: string, index: number) => `${index}-${item}`)
      }
    }
    .width('100%')
    .padding(StyleConstants.CARD_PADDING)
    .backgroundColor(StyleConstants.CARD_BG)
    .borderRadius(StyleConstants.CARD_RADIUS)
    .alignItems(HorizontalAlign.Start)
  }

  @Builder
  roomCard() {
    Column() {
      Row() {
        Text('虚拟房间')
          .fontSize(StyleConstants.FONT_L)
          .fontWeight(FontWeight.Medium)
          .fontColor(StyleConstants.TEXT_PRIMARY)
        Blank()
        Text(this.syncTip)
          .fontSize(StyleConstants.FONT_XS)
          .fontColor(StyleConstants.TEXT_SECONDARY)
      }
      .width('100%')

      Row() {
        TextInput({ text: this.roomUrl })
          .layoutWeight(1)
          .height(38)
          .fontSize(StyleConstants.FONT_XS)
          .backgroundColor('#F2F4F7')
          .borderRadius(10)
          .onChange((v: string) => {
            this.roomUrl = v;
          })
        Button('同步')
          .height(38)
          .width(56)
          .fontSize(StyleConstants.FONT_S)
          .backgroundColor(StyleConstants.ACCENT_SOFT)
          .fontColor(StyleConstants.ACCENT)
          .margin({ left: 8 })
          .onClick(() => {
            this.syncRoom();
          })
      }
      .width('100%')
      .margin({ top: 10 })
    }
    .width('100%')
    .padding(StyleConstants.CARD_PADDING)
    .backgroundColor(StyleConstants.CARD_BG)
    .borderRadius(StyleConstants.CARD_RADIUS)
    .margin({ bottom: StyleConstants.CARD_GAP })
    .alignItems(HorizontalAlign.Start)
  }
  build() {
    Column() {
      Row() {
        Column() {
          Text('智宿')
            .fontSize(StyleConstants.FONT_TITLE)
            .fontWeight(FontWeight.Bold)
            .fontColor(StyleConstants.TEXT_PRIMARY)
          Text(`智能宿舍 · ${this.devices.length} 台设备 · ${this.rules.length} 条规则`)
            .fontSize(StyleConstants.FONT_XS)
            .fontColor(StyleConstants.TEXT_SECONDARY)
            .margin({ top: 2 })
        }
        .alignItems(HorizontalAlign.Start)
        .layoutWeight(1)

        Text(this.awake ? '洛茜 · 在线' : '洛茜 · 待命')
          .fontSize(StyleConstants.FONT_XS)
          .fontColor(this.awake ? StyleConstants.SUCCESS : StyleConstants.TEXT_SECONDARY)
          .backgroundColor(this.awake ? '#E7F7F0' : '#EEF0F4')
          .padding({ left: 10, right: 10, top: 5, bottom: 5 })
          .borderRadius(20)
      }
      .width('100%')
      .padding({ left: 4, right: 4, top: 8, bottom: 12 })
      .alignItems(VerticalAlign.Center)

      Scroll() {
        Column() {
          this.butlerCard()
          this.envCard()
          this.roomCard()

          Text(`设备（${this.devices.length}）`)
            .fontSize(StyleConstants.FONT_L)
            .fontWeight(FontWeight.Medium)
            .fontColor(StyleConstants.TEXT_PRIMARY)
            .width('100%')
            .margin({ bottom: 8 })

          ForEach(this.devices, (item: Device, index: number) => {
            DeviceCard({
              name: item.name,
              room: item.room,
              typeLabel: item.typeLabel(),
              isOn: item.isOn,
              online: item.online,
              lampLevel: item.brightness,
              temperature: item.temperature,
              supportsBrightness: item.supportsBrightness(),
              supportsTemperature: item.supportsTemperature(),
              onToggle: (v: boolean) => {
                this.onToggle(index, v);
              },
              onBrightness: (v: number) => {
                this.onBrightness(index, v);
              },
              onTempStep: (delta: number) => {
                this.onTempStep(index, delta);
              }
            })
          }, (item: Device) => item.id)

          this.logCard()
        }
        .width('100%')
      }
      .layoutWeight(1)
      .width('100%')
      .scrollBar(BarState.Off)
      .align(Alignment.Top)
    }
    .width('100%')
    .height('100%')
    .padding({ left: 16, right: 16 })
    .backgroundColor(StyleConstants.PAGE_BG)
  }
}
