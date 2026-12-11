import { http } from '@kit.NetworkKit';
import { Device } from '../model/Device';
import { EnvSnapshot } from '../model/Rule';

/** 推给房间的环境数据 */
class RoomEnv {
  temperature: number;
  brightness: number;
  presence: number;

  constructor(temperature: number, brightness: number, presence: number) {
    this.temperature = temperature;
    this.brightness = brightness;
    this.presence = presence;
  }
}

/** 一次完整的状态快照 */
class RoomPayload {
  devices: Device[];
  env: RoomEnv;

  constructor(devices: Device[], env: RoomEnv) {
    this.devices = devices;
    this.env = env;
  }
}

export enum SyncResult {
  OK = 'ok',
  FAILED = 'failed',
  NO_URL = 'noUrl'
}

/** /api/voice 的返回体 */
class VoiceInbox {
  text: string = '';
}

/**
 * 把本地设备状态推送到「虚拟宿舍房间」。
 * 房间地址可在界面上修改，默认值来自 CommonConstants.ROOM_URL。
 */
export class RoomSync {
  /** 组装 JSON 文本 */
  static build(devices: Device[], env: EnvSnapshot): string {
    const payload: RoomPayload =
      new RoomPayload(devices, new RoomEnv(env.temperature, env.brightness, env.presence));
    return JSON.stringify(payload);
  }

  /** 推送一次；失败不抛异常，由调用方决定提示方式 */  static async push(baseUrl: string, devices: Device[], env: EnvSnapshot): Promise<SyncResult> {
    const url: string = baseUrl.trim();
    if (url.length === 0) {
      return SyncResult.NO_URL;
    }
    const target: string =
      (url.endsWith('/') ? url.substring(0, url.length - 1) : url) + '/api/state';
    const client: http.HttpRequest = http.createHttp();
    try {
      const res: http.HttpResponse = await client.request(target, {
        method: http.RequestMethod.POST,
        header: { 'Content-Type': 'application/json' } as Record<string, string>,
        extraData: RoomSync.build(devices, env),
        connectTimeout: 5000,
        readTimeout: 5000
      });
      return res.responseCode === 200 ? SyncResult.OK : SyncResult.FAILED;
    } catch (e) {
      return SyncResult.FAILED;
    } finally {
      client.destroy();
    }
  }

  /**
   * 取走一条待执行的语音指令（电脑端识别出来的文本）。
   * 没有指令时返回空串；任何异常都当作"没有"，不影响主流程。
   */
  static async pullVoice(baseUrl: string): Promise<string> {
    const url: string = baseUrl.trim();
    if (url.length === 0) {
      return '';
    }
    const target: string =
      (url.endsWith('/') ? url.substring(0, url.length - 1) : url) + '/api/voice';
    const client: http.HttpRequest = http.createHttp();
    try {
      const res: http.HttpResponse = await client.request(target, {
        method: http.RequestMethod.GET,
        expectDataType: http.HttpDataType.STRING,
        connectTimeout: 4000,
        readTimeout: 4000
      });
      if (res.responseCode !== 200) {
        return '';
      }
      const body: string = res.result as string;
      const inbox: VoiceInbox = JSON.parse(body) as VoiceInbox;
      return inbox.text.length > 0 ? inbox.text : '';
    } catch (e) {
      return '';
    } finally {
      client.destroy();
    }
  }
}
