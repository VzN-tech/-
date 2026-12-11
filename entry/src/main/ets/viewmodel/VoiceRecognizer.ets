import { speechRecognizer } from '@kit.CoreSpeechKit';
import { abilityAccessCtrl, common, Permissions } from '@kit.AbilityKit';

/**
 * 洛茜的麦克风输入。
 *
 * 用 CoreSpeechKit 的端侧语音识别（online: 0，不联网、不花钱）。
 * 设备不支持（例如模拟器没有语音引擎）时 init() 返回 false，
 * 调用方应降级到文字输入，而不是假装能用。
 */
export class VoiceRecognizer {
  private engine: speechRecognizer.SpeechRecognitionEngine | null = null;
  private readonly sessionId: string = 'dormlogic-voice';
  private listening: boolean = false;

  /** 识别到文字时回调（isFinal 为 true 表示这一句说完了） */
  private onText: (text: string, isFinal: boolean) => void;
  /** 出错时回调 */
  private onError: (message: string) => void;

  constructor(onText: (text: string, isFinal: boolean) => void,
              onError: (message: string) => void) {
    this.onText = onText;
    this.onError = onError;
  }

  /** 申请麦克风权限；返回是否已授予 */
  static async requestMic(context: common.UIAbilityContext): Promise<boolean> {
    try {
      const atManager: abilityAccessCtrl.AtManager = abilityAccessCtrl.createAtManager();
      const perms: Permissions[] = ['ohos.permission.MICROPHONE'];
      const result = await atManager.requestPermissionsFromUser(context, perms);
      return result.authResults.length > 0 && result.authResults[0] === 0;
    } catch (e) {
      return false;
    }
  }

  /** 创建引擎并绑定回调；返回是否可用 */
  async init(): Promise<boolean> {
    if (this.engine !== null) {
      return true;
    }
    try {
      const params: speechRecognizer.CreateEngineParams = {
        language: 'zh-CN',
        online: 0
      };
      this.engine = await speechRecognizer.createEngine(params);
    } catch (e) {
      this.engine = null;
      return false;
    }
    if (this.engine === null) {
      return false;
    }
    const listener: speechRecognizer.RecognitionListener = {
      onStart: (sessionId: string, eventMessage: string) => {
      },
      onEvent: (sessionId: string, eventCode: number, eventMessage: string) => {
      },
      onResult: (sessionId: string, result: speechRecognizer.SpeechRecognitionResult) => {
        this.onText(result.result, result.isFinal);
      },
      onComplete: (sessionId: string, eventMessage: string) => {
        this.listening = false;
      },
      onError: (sessionId: string, errorCode: number, errorMessage: string) => {
        this.listening = false;
        this.onError(`${errorMessage}（${errorCode}）`);
      }
    };
    this.engine.setListener(listener);
    return true;
  }

  /** 开始录音识别 */
  start(): boolean {
    if (this.engine === null) {
      return false;
    }
    const audioInfo: speechRecognizer.AudioInfo = {
      audioType: 'pcm',
      sampleRate: 16000,
      soundChannel: 1,
      sampleBit: 16
    };
    const params: speechRecognizer.StartParams = {
      sessionId: this.sessionId,
      audioInfo: audioInfo
    };
    try {
      this.engine.startListening(params);
      this.listening = true;
      return true;
    } catch (e) {
      this.listening = false;
      return false;
    }
  }

  /** 结束录音，等待最终结果 */
  stop(): void {
    if (this.engine === null || !this.listening) {
      return;
    }
    this.listening = false;
    try {
      this.engine.finish(this.sessionId);
    } catch (e) {
      this.onError('结束录音失败');
    }
  }

  isListening(): boolean {
    return this.listening;
  }

  /** 页面销毁时释放引擎 */
  release(): void {
    if (this.engine === null) {
      return;
    }
    try {
      this.engine.shutdown();
    } catch (e) {
      // 忽略释放异常
    }
    this.engine = null;
    this.listening = false;
  }
}
