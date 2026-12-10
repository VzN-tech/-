import { StyleConstants } from '../common/constants/StyleConstants';

/**
 * 设备卡片（纯展示组件）。
 * 只负责渲染 + 把用户操作通过回调抛给父组件，不直接改数据，
 * 这样设备状态只有一个来源，便于持久化与规则引擎复用。
 */
@Component
export struct DeviceCard {
  @Prop name: string = '';
  @Prop room: string = '';
  @Prop typeLabel: string = '';
  @Prop isOn: boolean = false;
  @Prop online: boolean = true;
  @Prop lampLevel: number = 80;
  @Prop temperature: number = 26;
  @Prop supportsBrightness: boolean = false;
  @Prop supportsTemperature: boolean = false;

  onToggle: (v: boolean) => void = (v: boolean) => {
  };
  onBrightness: (v: number) => void = (v: number) => {
  };
  onTempStep: (delta: number) => void = (delta: number) => {
  };

  build() {
    Column() {
      Row() {
        Column() {
          Row() {
            Text(this.name)
              .fontSize(StyleConstants.FONT_L)
              .fontWeight(FontWeight.Medium)
              .fontColor(this.online ? StyleConstants.TEXT_PRIMARY : StyleConstants.TEXT_SECONDARY)
            Text(this.typeLabel)
              .fontSize(StyleConstants.FONT_XS)
              .fontColor(StyleConstants.ACCENT)
              .backgroundColor(StyleConstants.ACCENT_SOFT)
              .borderRadius(6)
              .padding({ left: 6, right: 6, top: 2, bottom: 2 })
              .margin({ left: 8 })
            if (!this.online) {
              Text('离线')
                .fontSize(StyleConstants.FONT_XS)
                .fontColor(StyleConstants.DANGER)
                .margin({ left: 8 })
            }
          }

          Text(`${this.room} · ${this.isOn ? '已开启' : '已关闭'}`)
            .fontSize(StyleConstants.FONT_S)
            .fontColor(StyleConstants.TEXT_SECONDARY)
            .margin({ top: 4 })
        }
        .alignItems(HorizontalAlign.Start)
        .layoutWeight(1)

        Toggle({ type: ToggleType.Switch, isOn: this.isOn })
          .selectedColor(StyleConstants.ACCENT)
          .enabled(this.online)
          .onChange((v: boolean) => {
            this.onToggle(v);
          })
      }
      .width('100%')
      .alignItems(VerticalAlign.Center)

      if (this.supportsBrightness && this.isOn) {
        Row() {
          Text('亮度')
            .fontSize(StyleConstants.FONT_S)
            .fontColor(StyleConstants.TEXT_SECONDARY)
            .width(40)
          Slider({ value: this.lampLevel, min: 0, max: 100, step: 5 })
            .layoutWeight(1)
            .selectedColor(StyleConstants.ACCENT)
            .onChange((v: number) => {
              this.onBrightness(v);
            })
          Text(`${this.lampLevel}%`)
            .fontSize(StyleConstants.FONT_S)
            .fontColor(StyleConstants.TEXT_PRIMARY)
            .width(48)
            .textAlign(TextAlign.End)
        }
        .width('100%')
        .margin({ top: 10 })
        .alignItems(VerticalAlign.Center)
      }

      if (this.supportsTemperature) {
        Row() {
          Text('目标温度')
            .fontSize(StyleConstants.FONT_S)
            .fontColor(StyleConstants.TEXT_SECONDARY)
            .layoutWeight(1)
          Button('−')
            .type(ButtonType.Circle)
            .width(32)
            .height(32)
            .fontSize(StyleConstants.FONT_M)
            .backgroundColor(StyleConstants.ACCENT_SOFT)
            .fontColor(StyleConstants.ACCENT)
            .onClick(() => {
              this.onTempStep(-1);
            })
          Text(`${this.temperature}℃`)
            .fontSize(StyleConstants.FONT_M)
            .fontColor(StyleConstants.TEXT_PRIMARY)
            .width(64)
            .textAlign(TextAlign.Center)
          Button('+')
            .type(ButtonType.Circle)
            .width(32)
            .height(32)
            .fontSize(StyleConstants.FONT_M)
            .backgroundColor(StyleConstants.ACCENT_SOFT)
            .fontColor(StyleConstants.ACCENT)
            .onClick(() => {
              this.onTempStep(1);
            })
        }
        .width('100%')
        .margin({ top: 10 })
        .alignItems(VerticalAlign.Center)
      }
    }
    .width('100%')
    .padding(StyleConstants.CARD_PADDING)
    .backgroundColor(StyleConstants.CARD_BG)
    .borderRadius(StyleConstants.CARD_RADIUS)
    .margin({ bottom: StyleConstants.CARD_GAP })
    .alignItems(HorizontalAlign.Start)
  }
}
