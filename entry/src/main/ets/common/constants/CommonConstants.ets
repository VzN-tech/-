/**
 * 全局常量。
 * 唤醒策略、持久化键名都集中在这里，改行为只改这一个文件。
 */
export class CommonConstants {
  /** 语音管家名称：连续喊两次才唤醒 */
  static readonly BUTLER_NAME: string = '洛茜';
  /** 唤醒需要的次数 */
  static readonly WAKE_TIMES: number = 2;
  /** 两次呼唤的最大间隔（毫秒），超时则计数清零 */
  static readonly WAKE_WINDOW_MS: number = 6000;
  /** 唤醒后保持聆听的时长（毫秒） */
  static readonly LISTEN_TIMEOUT_MS: number = 15000;

  /** Preferences 文件名 */
  static readonly PREFS_NAME: string = 'dormlogic_store';
  /** 持久化键 */
  static readonly KEY_DEVICES: string = 'devices';
  static readonly KEY_RULES: string = 'rules';
  static readonly KEY_LOGS: string = 'logs';
  static readonly KEY_ENV: string = 'env';
  /** 执行日志最多保留条数 */
  static readonly MAX_LOGS: number = 60;

  /** 环境模拟默认值 */
  static readonly DEFAULT_TEMPERATURE: number = 26;
  static readonly DEFAULT_HUMIDITY: number = 55;
  static readonly DEFAULT_LIGHT: number = 300;

  /** 虚拟房间地址（可在界面修改） */
  static readonly ROOM_URL: string = 'https://spiritual-nationally-foot-occasion.trycloudflare.com';

  /** 日志 TAG */
  static readonly TAG: string = 'DormLogic';
}
