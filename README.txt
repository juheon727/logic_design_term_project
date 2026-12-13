[테트리스 실습 자료]

task1/tetris.v : 1단계 모범답안 (타일 0, 1번)
task2/tetris.v : 2단계 모범답안 (타일 0~4번). 시험의 시작 코드가 됨

게임 화면으로 실행 (task1 또는 task2 디렉토리에서)
  SDL_VIDEODRIVER=x11 SDL_FRAMEBUFFER_ACCELERATION=0 SDL_AUDIODRIVER=dummy \
  LD_LIBRARY_PATH=~/.local/lib/noshm python3 matris.py tetris.v

화면 없이 실행 (line clear, cycle 확인)
  python3 matris.py tetris.v --headless --seq sequence.txt

면적 확인
  cd systhesis && yosys synth.ys && grep "Chip area" stat.txt
