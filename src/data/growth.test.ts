import { growthFor } from './store';

describe('growthFor', () => {
  it('starts as a baby at level 1', () => {
    expect(growthFor(0)).toMatchObject({ level: 1, stage: 'baby', nextStage: 'friend', cyclesToNext: 3, progress: 0 });
  });

  it('becomes a friend after 3 cycles and a best friend after 9', () => {
    expect(growthFor(3)).toMatchObject({ level: 4, stage: 'friend', nextStage: 'bestFriend', cyclesToNext: 6, progress: 0 });
    expect(growthFor(9)).toMatchObject({ level: 10, stage: 'bestFriend', nextStage: null, cyclesToNext: 0, progress: 1 });
  });

  it('shows progress through the current stage', () => {
    expect(growthFor(6).progress).toBeCloseTo(0.5);
  });
});
