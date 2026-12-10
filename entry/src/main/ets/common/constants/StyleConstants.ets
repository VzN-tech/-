/**
 * 界面样式常量：颜色、圆角、间距、字号。
 * 所有页面统一引用，保证风格一致。
 */
export class StyleConstants {
  static readonly PAGE_BG: string = '#F4F6F9';
  static readonly CARD_BG: string = '#FFFFFF';
  static readonly CARD_RADIUS: number = 16;
  static readonly CARD_PADDING: number = 16;
  static readonly CARD_GAP: number = 12;

  static readonly TEXT_PRIMARY: string = '#1B1F27';
  static readonly TEXT_SECONDARY: string = '#7B8494';
  static readonly TEXT_INVERSE: string = '#FFFFFF';

  static readonly ACCENT: string = '#3A7BFD';
  static readonly ACCENT_SOFT: string = '#E8F0FE';
  static readonly SUCCESS: string = '#17A673';
  static readonly WARNING: string = '#F0A020';
  static readonly DANGER: string = '#E5484D';

  static readonly FONT_TITLE: number = 24;
  static readonly FONT_L: number = 18;
  static readonly FONT_M: number = 15;
  static readonly FONT_S: number = 13;
  static readonly FONT_XS: number = 11;
}
