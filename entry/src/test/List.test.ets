import localUnitTest from './LocalUnit.test';
import dormLogicTest from './DormLogic.test';

export default function testsuite() {
  localUnitTest();
  dormLogicTest();
}
