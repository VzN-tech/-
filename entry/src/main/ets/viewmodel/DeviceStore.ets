import { preferences } from '@kit.ArkData';
import { common } from '@kit.AbilityKit';
import { CommonConstants } from '../common/constants/CommonConstants';
import { Device, DeviceDto } from '../model/Device';

/**
 * 本地持久化仓库：负责把设备清单与执行日志存进 Preferences。
 * 只有 IO，不含业务逻辑，方便单元测试用 Mock 替换。
 */
export class DeviceStore {
  /** 打开（或创建）Preferences 实例 */
  private static async open(context: common.Context): Promise<preferences.Preferences> {
    return await preferences.getPreferences(context, CommonConstants.PREFS_NAME);
  }

  /** 读取设备清单；首次启动时写入种子数据 */
  static async loadDevices(context: common.Context): Promise<Device[]> {
    const store: preferences.Preferences = await DeviceStore.open(context);
    const raw: string = await store.get(CommonConstants.KEY_DEVICES, '') as string;
    if (raw.length === 0) {
      const seeded: Device[] = Device.seed();
      await DeviceStore.saveDevices(context, seeded);
      return seeded;
    }
    const list: Device[] = [];
    try {
      const dtos: DeviceDto[] = JSON.parse(raw) as DeviceDto[];
      for (const dto of dtos) {
        list.push(Device.fromDto(dto));
      }
    } catch (e) {
      // 数据损坏时退回种子数据，保证应用可用
      return Device.seed();
    }
    return list.length > 0 ? list : Device.seed();
  }

  static async saveDevices(context: common.Context, list: Device[]): Promise<void> {
    const store: preferences.Preferences = await DeviceStore.open(context);
    await store.put(CommonConstants.KEY_DEVICES, JSON.stringify(list));
    await store.flush();
  }

  /** 读取执行日志 */
  static async loadLogs(context: common.Context): Promise<string[]> {
    const store: preferences.Preferences = await DeviceStore.open(context);
    const raw: string = await store.get(CommonConstants.KEY_LOGS, '') as string;
    if (raw.length === 0) {
      return [];
    }
    try {
      return JSON.parse(raw) as string[];
    } catch (e) {
      return [];
    }
  }

  static async saveLogs(context: common.Context, logs: string[]): Promise<void> {
    const store: preferences.Preferences = await DeviceStore.open(context);
    await store.put(CommonConstants.KEY_LOGS, JSON.stringify(logs));
    await store.flush();
  }
}
