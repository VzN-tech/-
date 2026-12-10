/**
 * 设备实体。
 * 一个 Device 代表宿舍里的一台可控设备（灯、空调、风扇、窗帘、插座）。
 */
export enum DeviceType {
  LIGHT = 'light',
  AC = 'ac',
  FAN = 'fan',
  CURTAIN = 'curtain',
  SOCKET = 'socket'
}

/** 持久化用的扁平结构，和 Device 一一对应 */
export interface DeviceDto {
  id: string;
  name: string;
  room: string;
  type: string;
  isOn: boolean;
  brightness: number;
  temperature: number;
  online: boolean;
}

export class Device {
  id: string;
  name: string;
  room: string;
  type: DeviceType;
  /** 是否开启 */
  isOn: boolean;
  /** 亮度 0-100，仅灯有效 */
  brightness: number;
  /** 目标温度 16-30，仅空调有效 */
  temperature: number;
  /** 设备是否在线，用于模拟断网异常 */
  online: boolean;

  constructor(id: string, name: string, room: string, type: DeviceType,
              isOn: boolean = false, brightness: number = 80,
              temperature: number = 26, online: boolean = true) {
    this.id = id;
    this.name = name;
    this.room = room;
    this.type = type;
    this.isOn = isOn;
    this.brightness = brightness;
    this.temperature = temperature;
    this.online = online;
  }

  /** 设备类型对应的中文名 */
  typeLabel(): string {
    switch (this.type) {
      case DeviceType.LIGHT:
        return '灯';
      case DeviceType.AC:
        return '空调';
      case DeviceType.FAN:
        return '风扇';
      case DeviceType.CURTAIN:
        return '窗帘';
      case DeviceType.SOCKET:
        return '插座';
      default:
        return '设备';
    }
  }

  /** 是否支持调亮度 */
  supportsBrightness(): boolean {
    return this.type === DeviceType.LIGHT;
  }

  /** 是否支持调温度 */
  supportsTemperature(): boolean {
    return this.type === DeviceType.AC;
  }

  /** 从持久化数据还原 */
  static fromDto(dto: DeviceDto): Device {
    const d: Device = new Device(dto.id, dto.name, dto.room, Device.typeFromString(dto.type));
    d.isOn = dto.isOn;
    d.brightness = dto.brightness;
    d.temperature = dto.temperature;
    d.online = dto.online;
    return d;
  }

  static typeFromString(v: string): DeviceType {
    if (v === 'light') {
      return DeviceType.LIGHT;
    } else if (v === 'ac') {
      return DeviceType.AC;
    } else if (v === 'fan') {
      return DeviceType.FAN;
    } else if (v === 'curtain') {
      return DeviceType.CURTAIN;
    }
    return DeviceType.SOCKET;
  }

  /** 初始设备清单（首次启动时写入本地） */
  static seed(): Device[] {
    return [
      new Device('d1', '主灯', '宿舍', DeviceType.LIGHT, true, 80),
      new Device('d2', '床头灯', '宿舍', DeviceType.LIGHT, false, 40),
      new Device('d3', '空调', '宿舍', DeviceType.AC, false, 80, 26),
      new Device('d4', '风扇', '宿舍', DeviceType.FAN, false),
      new Device('d5', '窗帘', '宿舍', DeviceType.CURTAIN, false),
      new Device('d6', '书桌插座', '宿舍', DeviceType.SOCKET, true)
    ];
  }
}
