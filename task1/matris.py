#!/usr/bin/env python3
import pygame
from pygame import Rect, Surface
import random
import os
import final_project.task1.kezmenu as kezmenu
import sys
import pyverilator
import time
import pdb
import traceback
import argparse


import tkinter as tk
from tkinter import filedialog

from final_project.task1.tetrominoes import list_of_tetrominoes
from final_project.task1.tetrominoes import rotate

from final_project.task1.scores import load_score, write_score

class GameOver(Exception):
    """Exception used for its control flow properties"""

def get_sound(filename):
    return pygame.mixer.Sound(os.path.join(os.path.dirname(__file__), "resources", filename))

BGCOLOR = (15, 15, 20)
BORDERCOLOR = (140, 140, 140)

BLOCKSIZE = 30
BORDERWIDTH = 10

MATRIS_OFFSET = 20

MATRIX_WIDTH = 10
MATRIX_HEIGHT = 22

LEFT_MARGIN = 340

WIDTH = MATRIX_WIDTH*BLOCKSIZE + BORDERWIDTH*2 + MATRIS_OFFSET*2 + LEFT_MARGIN
HEIGHT = (MATRIX_HEIGHT-2)*BLOCKSIZE + BORDERWIDTH*2 + MATRIS_OFFSET*2

TRICKY_CENTERX = WIDTH-(WIDTH-(MATRIS_OFFSET+BLOCKSIZE*MATRIX_WIDTH+BORDERWIDTH*2))/2

VISIBLE_MATRIX_HEIGHT = MATRIX_HEIGHT - 2

RESPONSE_TIMEOUT = 200000  # 한 번의 요청을 이 cycle 안에 내지 않으면 게임 종료

parser = argparse.ArgumentParser(description="Tetris Final Project")

# 인자 추가
parser.add_argument("file", type=str, help="input verilog file")
parser.add_argument("--seq", type=str, default=None, help="sequence file (--headless와 함께 사용)")
parser.add_argument("--headless", action="store_true", help="화면 없이 --seq 시퀀스를 끝까지 실행하고 결과만 출력")

# 인자 파싱
args = parser.parse_args()

verilog_file = args.file

if args.headless:
    os.environ["SDL_VIDEODRIVER"] = "dummy"
    os.environ["SDL_AUDIODRIVER"] = "dummy"
    random.seed(0)

class SequenceManager:
    def __init__(self, filename="sequence.txt", load=False):
        self.filename = filename
        self.sequence = []
        self.message = None

    def add_to_sequence(self, bid):
        self.sequence.append(bid)

    def clear_sequence(self):
        self.sequence = []

    def get_next_sequence(self, idx):
        if idx < 0 or idx > len(self.sequence) - 1:
            return None, -1
        return list_of_tetrominoes[self.sequence[idx]], idx + 1

    def load_sequence(self):
        # select_file()
        root = tk.Tk()
        root.withdraw()
        root.attributes('-topmost', True)  # 창을 최상위로 설정
        root.update()
        file_path = filedialog.askopenfilename(initialdir="./", filetypes=(("Text file", "*.txt"),))
        if file_path:
            with open(file_path, 'r') as file:
                try:
                    self.sequence = []
                    for line in file:
                        stripped_line = line.strip()
                        if stripped_line not in {'0', '1', '2', '3', '4', '5', '6'}:
                            raise ValueError(f"Invalid value in input file.")
                        self.sequence.append(int(stripped_line))
                    self.message = ""
                    self.message = "Loaded from " + os.path.basename(file_path)
                except ValueError as e:
                    self.message = str(e)
                    self.clear_sequence()

        # file_path = "x.txt"
        # with open(file_path, 'r') as file:
        #     try:
        #         self.sequence = []
        #         for line in file:
        #             stripped_line = line.strip()
        #             if stripped_line not in {'0', '1', '2', '3', '4', '5', '6'}:
        #                 raise ValueError(f"Invalid value in input file.")
        #             self.sequence.append(int(stripped_line))
        #         self.message = ""
        #         self.message = "Loaded from " + file_path
        #     except ValueError as e:
        #         self.message = str(e)
        #         clear_sequence()

    def save_sequence(self):
        if len(self.sequence) == 0:
            self.message = "Empty sequnce"
            return
        root = tk.Tk()
        root.withdraw()  # Hide the main tkinter window
        file_path = filedialog.asksaveasfilename(defaultextension=".txt", filetypes=[("Text files", "*.txt"), ("All files", "*.*")])
        if file_path:
            with open(file_path, 'w') as file:
                for idx in self.sequence:
                    file.write(f"{idx}\n")
                self.message = "Saved to " + os.path.basename(file_path)
        # file_path = "sequence.txt"
        # with open(file_path, 'w') as file:
        #     for block_id in self.sequence:
        #         file.write(f"{block_id}\n")
        #     self.message = "Saved to " + file_path

class Matris(object):
    def __init__(self, random_mode = False, sequence_manager = None, debug=False):
        self.surface = screen.subsurface(Rect((MATRIS_OFFSET+BORDERWIDTH, MATRIS_OFFSET+BORDERWIDTH),
                                              (MATRIX_WIDTH * BLOCKSIZE, (MATRIX_HEIGHT-2) * BLOCKSIZE)))

        self.matrix = dict()
        for y in range(MATRIX_HEIGHT):
            for x in range(MATRIX_WIDTH):
                self.matrix[(y,x)] = None

        self.random = random_mode
        self.sequence_manager = sequence_manager
        self.next_idx = 0
        self.debug=debug
        self.first_drop = True
        self.pass_next_call = False
        
        if random_mode:
            idx = random.randrange(0, len(list_of_tetrominoes))
            self.next_tetromino = list_of_tetrominoes[idx]
            self.sequence_manager.add_to_sequence(idx)
        else:
            self.next_tetromino, self.next_idx = self.sequence_manager.get_next_sequence(self.next_idx)

        self.set_tetrominoes()
        self.shadow_tetromino = (0, 0, 3)
        self.tetromino_rotation = 0
        self.next_rot = 0
        self.next_x = 0
        self.downwards_timer = 0
        self.downwards_speed = 1 # Move down every 400 ms

        self.movement_keys = {'left': 0, 'right': 0}
        self.movement_keys_speed = 0.05
        self.movement_keys_timer = (-self.movement_keys_speed)*2
        
        
        self.gamespeed = 100  # Generate 100 blocks every 1 sec

        self.verilogTime = 0
        self.score = 0
        self.lines = 0
        self.last_locate_time = 0
        self.total_cycles = 0
        self.tiles_located = 0
        self.average_cycles = 0

        
        self.paused = False

        self.client_ready = False
        self.timeout = False

        # self.highscore = load_score()
        # self.played_highscorebeaten_sound = False

        # self.gameover_sound = get_sound("gameover.wav")
        # self.linescleared_sound = get_sound("linecleared.wav")
        # self.highscorebeaten_sound = get_sound("highscorebeaten.wav")



    def set_tetrominoes(self):
        self.current_tetromino = self.next_tetromino
        if self.random:
            idx = random.randrange(0, len(list_of_tetrominoes))
            self.next_tetromino = list_of_tetrominoes[idx]
            self.sequence_manager.add_to_sequence(idx)
        else:
            self.next_tetromino, self.next_idx = self.sequence_manager.get_next_sequence(self.next_idx)
            # print(self.next_idx)
        
        if self.next_tetromino is not None:
            self.surface_of_next_tetromino = self.construct_surface_of_next_tetromino()
        self.tetromino_rotation = 0

        if self.current_tetromino is not None:
            self.tetromino_block = self.block(self.current_tetromino.color)
            self.shadow_block = self.block(self.current_tetromino.color, shadow=True)
            # self.tetromino_position = (0,4) if len(self.current_tetromino.shape) == 2 else (0, 3)
            self.tetromino_position = (0,4)

    def hard_drop(self):

        amount = 0
        while self.request_movement('down'):
            amount += 1
        self.score += 10*amount
        self.lock_tetromino()


    def convert(self, x):
        if x >= 9:
            x -= 16
        return x
    
    def verilog_step(self):
        sim.io.clk = not sim.io.clk
        sim.io.clk = not sim.io.clk
        sim.eval()
        
    def verilog_server_ready(self, tile_type):
        sim.io.host_ready = 1
        
        sim.io.tile_type = tile_type

    def verilog_read_response(self):
        
        xrot_request = None
        matrix_req = None

        waited = 0
        while True:
            self.verilog_step()
            self.verilogTime += 1
            waited += 1
            if waited > RESPONSE_TIMEOUT:
                self.timeout = True
                self.gameover()
            if sim.io.set_tile == 1:
                x = self.convert(int(format(sim.io.col, '04b'), 2))
                x -= 4
                #x = int(format(sim.io.x, '04b'), 2)
                rotation = int(format(sim.io.rotation, '02b'), 2)
                sim.io.host_ready = 0
                xrot_request = (x, rotation)
                # if self.debug:
                    # self.tetromino_rotation = rotation
                    # print(self.current_tetromino)
                    # print(len(self.current_tetromino.shape))

                    # if len(self.current_tetromino.shape) == 2:
                    #     self.shadow_tetromino = (rotation, self.tetromino_position[0], x + 4)
                    # else:
                    #     self.shadow_tetromino = (rotation, self.tetromino_position[0], x + 3)
                    # self.shadow_tetromino = (rotation, self.tetromino_position[0], x)
                    # print(self.shadow_tetromino)
                    # self.tetromino_position = (x, 0)
                    # print(x, self.tetromino_position)
                # print(x)
                # self.shadow_tetromino = (rotation, self.tetromino_position[0], x)
                break
            elif sim.io.row_req == 1:
                #y = self.convert(int(format(sim.io.y, '06b'), 2))
                y = int(format(sim.io.row, '06b'), 2)
                sim.io.host_ready = 0
                matrix_req = y
                break
            
        return xrot_request, matrix_req
          
      
    def verilog_map_response(self, x_map):
        sim.io.row_info = int(''.join(str(bit) for bit in x_map), 2)


    def verilog_server_busy(self):
        sim.io.host_ready = 0
        sim.io.tile_type = 0 
    
    def wait_key(self):
        waiting = True
        while waiting:
            events = pygame.event.get();
            for event in events:
                if event.type == pygame.KEYDOWN:
                    waiting = False

    def update(self, timepassed):
        events = pygame.event.get()
        for event in events:
            if event.type == pygame.QUIT:
                self.gameover(full_exit=True)
            if event.type == pygame.KEYDOWN:
                if event.key == pygame.K_ESCAPE:
                    self.gameover()
                elif self.debug is False and event.key == pygame.K_RIGHTBRACKET:
                    # print("SPEED UP")
                    self.downwards_speed = self.downwards_speed - 0.05
                elif self.debug is False and event.key == pygame.K_LEFTBRACKET:
                    # print("SPEED DOWN")
                    self.downwards_speed = self.downwards_speed + 0.05
        if self.debug is False:
            # print(self.downwards_timer, self.downwards_speed)
            self.downwards_timer = self.downwards_timer + timepassed
            if self.pass_next_call or self.downwards_timer > self.downwards_speed:
                self.downwards_timer = 0
            else:
                return False

        self.needs_redraw = False

        if self.client_ready is False:
            if sim.io.client_ready == 0:
                self.verilog_step();
                self.verilogTime += 1
                return
            self.client_ready = True

        self.verilog_server_ready(self.current_tetromino.block_id)

        XROT_REQ, MAP_REQ = self.verilog_read_response()

        self.verilog_server_busy()

        # 다음 블록을 줄 때까지 호스트는 5cycle 걸리도록
        for _ in range(5):
            sim.io.tile_type = random.randint(0, 15)
            sim.io.row_info = random.randint(0, 1023)
            self.verilog_step()
            self.verilogTime += 1

        if self.debug:  # 키 입력할 때마다 배치
            if self.pass_next_call is False:
                self.wait_key()

        self.first_drop = False

        if XROT_REQ is not None:
            self.pass_next_call = False
            MOV, ROT = XROT_REQ
            self.next_x = MOV
            self.next_rot = ROT

            for _ in range(ROT):
                self.request_rotation()
            
            if MOV > 0:
                for _ in range(MOV):
                    self.request_movement('right')
            else:
                for _ in range(-MOV):
                    self.request_movement('left')
            self.hard_drop()
            
            # self.total_cycles += (self.verilogTime - self.last_locate_time)
            self.tiles_located += 1
            # self.last_locate_time = self.verilogTime

        elif MAP_REQ is not None:
            self.pass_next_call = True
            if 0 <= MAP_REQ < MATRIX_HEIGHT:
                X_map = [0 for _ in range(MATRIX_WIDTH)]
                Y = MAP_REQ + 2
                for x in range(MATRIX_WIDTH):
                    if self.matrix.get((Y, x)) is not None:
                        if self.matrix[(Y, x)][0] == "block":
                            X_map[x] = 1
                self.verilog_map_response(X_map)
        
        return self.needs_redraw


    def draw_surface(self, shadow=False):
        """
        Draws the image of the current tetromino
        """
        # print(self.next_rot, self.next_x)
        # if shadow is True:
        #     with_tetromino = self.blend(matrix=self.place_shadow())
        # else:
        #     with_tetromino = self.blend()  
        # no shadow
        with_tetromino = self.blend()
        if with_tetromino is False:
            self.gameover()

        for y in range(MATRIX_HEIGHT):
            for x in range(MATRIX_WIDTH):

                #                                       I hide the 2 first rows by drawing them outside of the surface
                block_location = Rect(x*BLOCKSIZE, (y*BLOCKSIZE - 2*BLOCKSIZE), BLOCKSIZE, BLOCKSIZE)
                if with_tetromino[(y,x)] is None:
                    self.surface.fill(BGCOLOR, block_location)
                else:
                    if with_tetromino[(y,x)][0] == 'shadow':
                        self.surface.fill(BGCOLOR, block_location)
                    
                    self.surface.blit(with_tetromino[(y,x)][1], block_location)
        
                    
    def gameover(self, full_exit=False):
        """
        Gameover occurs when a new tetromino does not fit after the old one has died, either
        after a "natural" drop or a hard drop by the player. That is why `self.lock_tetromino`
        is responsible for checking if it's game over.
        """

        # write_score(self.score)
        
        if full_exit:
            exit()
        else:
            raise GameOver("Sucker!")

    def place_shadow(self):
        """
        Draws shadow of tetromino so player can see where it will be placed
        """
        
        # if self.first:
        #     posY, posX = self.tetromino_position
        # else:
        #     posY, posX = self.tetromino_position[0], self.next_x
        #     # print(self.next_x)
        # posY, posX = self.tetromino_position[0], self.tetromino_position[1]
        # posY, posX = self.shadow_tetromino[1], self.shadow_tetromino[2]
        posY, posX = self.tetromino_position
        # print("place shadow", posY, posX)
        while self.blend(position=(posY, posX)):
            posY += 1

        position = (posY-1, posX)       

        return self.blend(position=position, shadow=True)

    def fits_in_matrix(self, shape, position):
        """
        Checks if tetromino fits on the board
        """
        posY, posX = position
        for x in range(posX, posX+len(shape)):
            for y in range(posY, posY+len(shape)):
                if self.matrix.get((y, x), False) is False and shape[y-posY][x-posX]: # outside matrix
                    return False

        return position
                    

    def request_rotation(self):
        """
        Checks if tetromino can rotate
        Returns the tetromino's rotation position if possible
        """
        rotation = (self.tetromino_rotation + 1) % 4
        shape = self.rotated(rotation)

        y, x = self.tetromino_position

        position = (self.fits_in_matrix(shape, (y, x)) or
                    self.fits_in_matrix(shape, (y, x+1)) or
                    self.fits_in_matrix(shape, (y, x-1)) or
                    self.fits_in_matrix(shape, (y, x+2)) or
                    self.fits_in_matrix(shape, (y, x-2)))
        # ^ That's how wall-kick is implemented

        if position and self.blend(shape, position):
            self.tetromino_rotation = rotation
            self.tetromino_position = position
            
            self.needs_redraw = True
            return self.tetromino_rotation
        else:
            return False
            
    def request_movement(self, direction):
        """
        Checks if teteromino can move in the given direction and returns its new position if movement is possible
        """
        posY, posX = self.tetromino_position
        if direction == 'left' and self.blend(position=(posY, posX-1)):
            self.tetromino_position = (posY, posX-1)
            self.needs_redraw = True
            return self.tetromino_position
        elif direction == 'right' and self.blend(position=(posY, posX+1)):
            self.tetromino_position = (posY, posX+1)
            self.needs_redraw = True
            return self.tetromino_position
        elif direction == 'up' and self.blend(position=(posY-1, posX)):
            self.needs_redraw = True
            self.tetromino_position = (posY-1, posX)
            return self.tetromino_position
        elif direction == 'down' and self.blend(position=(posY+1, posX)):
            self.needs_redraw = True
            self.tetromino_position = (posY+1, posX)
            return self.tetromino_position
        else:
            return False

    def rotated(self, rotation=None, shadow=False):
        """
        Rotates tetromino
        """
        if rotation is None and shadow is False:
            rotation = self.tetromino_rotation
        # elif rotation is None and shadow is True:
        #     rotation = self.next_rot
        # print(shadow, rotation)
        return rotate(self.current_tetromino.shape, rotation)

    def block(self, color, shadow=False):
        """
        Sets visual information for tetromino
        """
        colors = {'blue':   (105, 105, 255),
                  'yellow': (225, 242, 41),
                  'pink':   (242, 41, 195),
                  'green':  (22, 181, 64),
                  'red':    (204, 22, 22),
                  'orange': (245, 144, 12),
                  'cyan':   (10, 255, 226)}


        if shadow:
            end = [90] # end is the alpha value
        else:
            end = [] # Adding this to the end will not change the array, thus no alpha value

        border = Surface((BLOCKSIZE, BLOCKSIZE), pygame.SRCALPHA, 32)
        border.fill(list(map(lambda c: c*0.5, colors[color])) + end)

        borderwidth = 2

        box = Surface((BLOCKSIZE-borderwidth*2, BLOCKSIZE-borderwidth*2), pygame.SRCALPHA, 32)
        boxarr = pygame.PixelArray(box)
        for x in range(len(boxarr)):
            for y in range(len(boxarr)):
                boxarr[x][y] = tuple(list(map(lambda c: min(255, int(c*random.uniform(0.8, 1.2))), colors[color])) + end) 

        del boxarr # deleting boxarr or else the box surface will be 'locked' or something like that and won't blit.
        border.blit(box, Rect(borderwidth, borderwidth, 0, 0))


        return border

    def lock_tetromino(self):
        """
        This method is called whenever the falling tetromino "dies". `self.matrix` is updated,
        the lines are counted and cleared, and a new tetromino is chosen.
        """
        self.matrix = self.blend()

        if self.matrix == False:
            self.gameover()

        lines_cleared = self.remove_lines()
        self.lines += lines_cleared

        if lines_cleared:
            # if lines_cleared >= 4:
            #     self.linescleared_sound.play()
            self.score += 100 * (lines_cleared**2)

            # if not self.played_highscorebeaten_sound and self.score > self.highscore:
            #     if self.highscore != 0:
            #         self.highscorebeaten_sound.play()
            #     self.played_highscorebeaten_sound = True


        self.set_tetrominoes()

        if self.current_tetromino is None or not self.blend():
            # self.gameover_sound.play()
            self.gameover()
            # time.sleep(100)
            
        self.needs_redraw = True

    def remove_lines(self):
        """
        Removes lines from the board
        """
        lines = []
        for y in range(MATRIX_HEIGHT):
            #Checks if row if full, for each row
            line = (y, [])
            for x in range(MATRIX_WIDTH):
                if self.matrix[(y,x)]:
                    line[1].append(x)
            if len(line[1]) == MATRIX_WIDTH:
                lines.append(y)

        for line in sorted(lines):
            #Moves lines down one row
            for x in range(MATRIX_WIDTH):
                self.matrix[(line,x)] = None
            for y in range(0, line+1)[::-1]:
                for x in range(MATRIX_WIDTH):
                    self.matrix[(y,x)] = self.matrix.get((y-1,x), None)

        return len(lines)

    def blend(self, shape=None, position=None, matrix=None, shadow=False):
        """
        Does `shape` at `position` fit in `matrix`? If so, return a new copy of `matrix` where all
        the squares of `shape` have been placed in `matrix`. Otherwise, return False.
        
        This method is often used simply as a test, for example to see if an action by the player is valid.
        It is also used in `self.draw_surface` to paint the falling tetromino and its shadow on the screen.
        """
        if shape is None:
            shape = self.rotated()
        if position is None:
            position = self.tetromino_position
        # print(shape)
        copy = dict(self.matrix if matrix is None else matrix)
        posY, posX = position
        for x in range(posX, posX+len(shape)):
            for y in range(posY, posY+len(shape)):
                if (copy.get((y, x), False) is False and shape[y-posY][x-posX] # shape is outside the matrix
                    or # coordinate is occupied by something else which isn't a shadow
                    copy.get((y,x)) and shape[y-posY][x-posX] and copy[(y,x)][0] != 'shadow'):

                    return False # Blend failed; `shape` at `position` breaks the matrix

                elif shape[y-posY][x-posX]:
                    copy[(y,x)] = ('shadow', self.shadow_block) if shadow else ('block', self.tetromino_block)

        return copy

    def construct_surface_of_next_tetromino(self):
        """
        Draws the image of the next tetromino
        """
        shape = self.next_tetromino.shape
        surf = Surface((len(shape)*BLOCKSIZE, len(shape)*BLOCKSIZE), pygame.SRCALPHA, 32)

        for y in range(len(shape)):
            for x in range(len(shape)):
                if shape[y][x]:
                    surf.blit(self.block(self.next_tetromino.color), (x*BLOCKSIZE, y*BLOCKSIZE))
        return surf

class Game(object):
    
    def main(self, screen, random_mode = False, sequence_manager = None, debug=False):
        sys.path.append('./verilator/bin')
        try:
            global sim
            sim = pyverilator.PyVerilator.build(verilog_file)
            sim.io.reset = 1
            sim.eval()
            sim.io.reset = 0
            sim.eval()
            
            clock = pygame.time.Clock()
            self.matris = Matris(random_mode = random_mode, sequence_manager = sequence_manager, debug=debug)

            screen.blit(construct_nightmare(screen.get_size()), (0,0))
            matris_border = Surface((MATRIX_WIDTH*BLOCKSIZE+BORDERWIDTH*2, VISIBLE_MATRIX_HEIGHT*BLOCKSIZE+BORDERWIDTH*2))
            matris_border.fill(BORDERCOLOR)
            screen.blit(matris_border, (MATRIS_OFFSET,MATRIS_OFFSET))
            self.redraw()
            while True:
                try:
                    timepassed = clock.tick(50)
                    if self.matris.update(timepassed/1000.):
                        self.redraw()
                except GameOver as e:
                    waiting_for_key = True
                    while waiting_for_key:
                        for event in pygame.event.get():
                            if event.type == pygame.KEYDOWN:
                                return
                    return
      
        except Exception as e:
            print("compilation Failed {}".format(e))
            traceback.print_exc()
            return        

    def redraw(self):
        """
        Redraws the information panel and next termoino panel
        """
        if not self.matris.paused:
            self.blit_next_tetromino(self.matris.surface_of_next_tetromino)
            self.blit_info()

            self.matris.draw_surface()

        pygame.display.flip()


    def blit_info(self):
        """
        Draws information panel
        """
        textcolor = (255, 255, 255)
        font = pygame.font.Font(None, 30)
        width = (WIDTH-(MATRIS_OFFSET+BLOCKSIZE*MATRIX_WIDTH+BORDERWIDTH*2)) - MATRIS_OFFSET*2

        def renderpair(text, val):
            text = font.render(text, True, textcolor)
            val = font.render(str(val), True, textcolor)

            surf = Surface((width, text.get_rect().height + BORDERWIDTH*2), pygame.SRCALPHA, 32)

            surf.blit(text, text.get_rect(top=BORDERWIDTH+10, left=BORDERWIDTH+10))
            surf.blit(val, val.get_rect(top=BORDERWIDTH+10, right=width-(BORDERWIDTH+10)))
            return surf
        
        #Resizes side panel to allow for all information to be display there.
        scoresurf = renderpair("Score", self.matris.score)
        verilogTime = renderpair("Verilog Cycles", self.matris.verilogTime)
        if self.matris.tiles_located != 0:
            cyclesurf = renderpair("Average Cycles", int(self.matris.verilogTime / self.matris.tiles_located))
        else:
            cyclesurf = renderpair("Average Cycles", 0)
        linessurf = renderpair("Lines Cleared", self.matris.lines)

        height = 20 + (verilogTime.get_rect().height + 
                       cyclesurf.get_rect().height +
                       scoresurf.get_rect().height +
                       linessurf.get_rect().height)
        
        #Colours side panel
        area = Surface((width, height))
        area.fill(BORDERCOLOR)
        area.fill(BGCOLOR, Rect(BORDERWIDTH, BORDERWIDTH, width-BORDERWIDTH*2, height-BORDERWIDTH*2))
        
        #Draws side panel
        area.blit(verilogTime, (0,0))
        area.blit(cyclesurf, (0, verilogTime.get_rect().height))
        area.blit(scoresurf, (0, verilogTime.get_rect().height + cyclesurf.get_rect().height))
        area.blit(linessurf, (0, verilogTime.get_rect().height + cyclesurf.get_rect().height + scoresurf.get_rect().height))

        screen.blit(area, area.get_rect(bottom=HEIGHT-MATRIS_OFFSET, centerx=TRICKY_CENTERX))


    def blit_next_tetromino(self, tetromino_surf):
        """
        Draws the next tetromino in a box to the side of the board
        """
        area = Surface((BLOCKSIZE*5, BLOCKSIZE*5))
        area.fill(BORDERCOLOR)
        area.fill(BGCOLOR, Rect(BORDERWIDTH, BORDERWIDTH, BLOCKSIZE*5-BORDERWIDTH*2, BLOCKSIZE*5-BORDERWIDTH*2))

        areasize = area.get_size()[0]
        tetromino_surf_size = tetromino_surf.get_size()[0]
        # ^^ I'm assuming width and height are the same

        center = areasize/2 - tetromino_surf_size/2
        area.blit(tetromino_surf, (center, center))

        screen.blit(area, area.get_rect(top=MATRIS_OFFSET, centerx=TRICKY_CENTERX))

class Menu(object):
    """
    Creates main menu
    """
    running = True

    def __init__(self):
        self.sequence_manager = SequenceManager()
        self.message = None
        self.message_time = 0
        self.game = None

        self.message_from_sm = False

    def play_game_random(self):
        self.sequence_manager.clear_sequence()
        self.game.main(screen, random_mode=True, sequence_manager=self.sequence_manager)

    def play_game_from_sequence(self):
        if len(self.sequence_manager.sequence) > 0:
            self.game.main(screen, random_mode=False, sequence_manager=self.sequence_manager)
        else:
            self.message_from_sm = False
            self.message_time = time.time()
            self.message = "Please load valid file"
    
    def play_game_step_by_step(self, random=True):
        if random:
            self.game.main(screen, random_mode=True, sequence_manager=self.sequence_manager, debug=True)
        elif len(self.sequence_manager.sequence) > 0:
            self.game.main(screen, random_mode=False, sequence_manager=self.sequence_manager, debug=True)
        else:
            self.message_from_sm = False
            self.message_time = time.time()
            self.message = "Please load valid file"

    def load_sequence(self):
        self.message_from_sm = True
        self.message_time = time.time()
        self.sequence_manager.load_sequence()

    def save_last_sequence(self):
        self.message_from_sm = True
        self.message_time = time.time()
        self.sequence_manager.save_sequence()


    def main(self, screen):
        clock = pygame.time.Clock()
        self.game = Game()
        menu = kezmenu.KezMenu(
            ['Play Random Mode!', lambda: self.play_game_random()],
            ['Run Sequence!', lambda: self.play_game_from_sequence()],
            ['Debug Mode(Random)', lambda: self.play_game_step_by_step(True)],
            ['Debug Mode(Sequence)', lambda: self.play_game_step_by_step(False)],
            ['Load Sequence', lambda: self.load_sequence()],
            ['Save Last Sequence', lambda: self.save_last_sequence()],
            ['Quit', lambda: exit()],
        )
        
        menu.position = (50, 50)
        menu.enableEffect('enlarge-font-on-focus', font=None, size=60, enlarge_factor=1.2, enlarge_time=0.3)
        menu.color = (255,255,255)
        menu.focus_color = (40, 200, 40)
        
        nightmare = construct_nightmare(screen.get_size())
        # highscoresurf = self.construct_highscoresurf() #Loads highscore onto menu

        # timepassed = clock.tick(30) / 1000.
        
        while self.running:
            # timepassed = clock.tick(30) / 1000.

            events = pygame.event.get()
            for event in events:
                if event.type == pygame.QUIT:
                    self.running = False

            menu.update(events)

            screen.blit(nightmare, (0, 0))
            # screen.blit(highscoresurf, highscoresurf.get_rect(right=WIDTH - 50, bottom=HEIGHT - 50))
            menu.draw(screen)

            message = self.sequence_manager.message if self.message_from_sm else self.message
            if message is not None:
                if time.time() - self.message_time < 5:
                    error_font = pygame.font.Font(None, 36)
                    error_text = error_font.render(message, True, (255, 0, 0))
                    screen.blit(error_text, (50, HEIGHT - 100))
                else:
                    self.sequence_manager.message = None
                    self.message = None
                    
            pygame.display.flip()

    # def construct_highscoresurf(self):
    #     """
    #     Loads high score from file
    #     """
    #     font = pygame.font.Font(None, 50)
    #     highscore = load_score()
    #     text = "Highscore: {}".format(highscore)
    #     return font.render(text, True, (255,255,255))

def construct_nightmare(size):
    """
    Constructs background image
    """
    surf = Surface(size)

    boxsize = 8
    bordersize = 1
    vals = '1235' # only the lower values, for darker colors and greater fear
    arr = pygame.PixelArray(surf)
    for x in range(0, len(arr), boxsize):
        for y in range(0, len(arr[x]), boxsize):

            color = int(''.join([random.choice(vals) + random.choice(vals) for _ in range(3)]), 16)

            for LX in range(x, x+(boxsize - bordersize)):
                for LY in range(y, y+(boxsize - bordersize)):
                    if LX < len(arr) and LY < len(arr[x]):
                        arr[LX][LY] = color
    del arr
    return surf

def run_headless(seq_file):
    """
    화면 없이 시퀀스를 끝까지 실행하고 결과를 한 줄로 출력
    """
    global sim
    sequence_manager = SequenceManager()
    with open(seq_file) as f:
        sequence_manager.sequence = [int(line) for line in f if line.strip()]

    sim = pyverilator.PyVerilator.build(verilog_file)
    sim.io.reset = 1
    sim.eval()
    sim.io.reset = 0
    sim.eval()

    matris = Matris(random_mode=False, sequence_manager=sequence_manager)
    matris.downwards_speed = -1
    try:
        while True:
            matris.update(0)
    except GameOver:
        pass

    completed = matris.current_tetromino is None
    avg_cycles = matris.verilogTime // matris.tiles_located if matris.tiles_located else 0
    print("RESULT lines={} tiles={}/{} avg_cycles={} total_cycles={} completed={} timeout={}".format(
        matris.lines, matris.tiles_located, len(sequence_manager.sequence), avg_cycles,
        matris.verilogTime, int(completed), int(matris.timeout)))

if __name__ == '__main__':
    pygame.init()

    if args.headless:
        screen = pygame.display.set_mode((WIDTH, HEIGHT))
        run_headless(args.seq)
        sys.exit(0)

    screen = pygame.display.set_mode((WIDTH, HEIGHT))
    pygame.display.set_caption("LogicDesign Final Project")
    menu = Menu()
    menu.main(screen)
