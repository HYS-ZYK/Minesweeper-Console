# frozen_string_literal: true

require 'io/console'

class GridCell
        attr_accessor :has_mine, :mines_around, :if_open, :if_flagged

        def initialize
                @has_mine     = false
                @if_open      = false
                @if_flagged   = false
                @mines_around = 0
        end
end

class BoardState
        attr_accessor :board, :rest_mines, :total_mines
        NEIGHBOR_OFFSETS = ([-1, 0, 1].product([-1, 0, 1]) - [[0, 0]]).freeze

        def initialize
                @board = Array.new(16) do
                        Array.new(16) { GridCell.new }
                end

                @rest_mines  = 0
                @total_mines = 0
        end

        def is_valid?(y, x)
                x.between?(0, 15) && y.between?(0, 15)
        end

        def reset
                16.times do |row|
                        16.times do |column|
                                @board[row][column].has_mine     = false
                                @board[row][column].if_open      = false
                                @board[row][column].mines_around = 0
                                @board[row][column].if_flagged   = false
                        end
                end

                @rest_mines  = 0
                @total_mines = 0
        end

        def neighbor_coordinates(row, column)
                NEIGHBOR_OFFSETS.filter_map do |delta_row, delta_column|
                        next_row    = row    + delta_row
                        next_column = column + delta_column
                        [next_row, next_column] if is_valid?(next_row, next_column)
                end
        end

        def place_mine(y, x)
                @board[y][x].has_mine = true
                neighbor_coordinates(y, x).each do |next_row, next_column|
                        @board[next_row][next_column].mines_around += 1
                end

                @rest_mines  += 1
                @total_mines += 1
        end

        def generate_mines_reservoir(mine_count, excluded_cells = [])
                reservoir  = []
                seen_count = 0

                16.times do |row|
                        16.times do |column|
                                coord = [row, column]
                                next if excluded_cells.include?(coord)

                                seen_count += 1
                                if reservoir.length < mine_count
                                        reservoir << coord
                                else
                                        replace_index = rand(seen_count)
                                        reservoir[replace_index] = coord if replace_index < mine_count
                                end
                        end
                end

                reservoir.each do |row, column|
                        place_mine(row, column)
                end
        end

        def count_mine
                @rest_mines
        end

        def count_mine_around(y, x)
                @board[y][x].mines_around
        end
end

module GameRenderer
        class << self
                def show_rest_mines(board_state)
                        puts "Mines: #{board_state.rest_mines}"
                end

                def show_board(board_state, point_y, point_x)
                        16.times do |row|
                                16.times do |column|
                                        cell  = board_state.board[row][column]
                                        color = nil

                                        text = if !cell.if_open
                                                       if cell.if_flagged
                                                               color = "31" # 红色
                                                               "[#]"
                                                       else
                                                               "[?]"
                                                       end
                                               elsif cell.has_mine
                                                       "[*]"
                                               elsif cell.mines_around == 0
                                                       "[ ]"
                                               else
                                                       color = "1;38;2;0;0;255"
                                                       "[#{cell.mines_around}]"
                                               end

                                        codes = []
                                        codes << "7" if row == point_y && column == point_x
                                        codes << color if color

                                        if codes.empty?
                                                print text
                                        else
                                                print "\e[#{codes.join(';')}m#{text}\e[0m"
                                        end
                                end
                                puts
                        end
                end

                def show_game_over
                        puts "Game Over! Press R to reset or Q to quit."
                end

                def show_game_win
                        puts "Game Win! Press R to reset or Q to quit."
                end

                def show_total_mines(board_state)
                        puts "Total Mines: #{board_state.total_mines}"
                end

                def show_ui(board_state, game_over, game_win, point_y, point_x)
                        clear_screen
                        show_total_mines(board_state)
                        show_rest_mines(board_state)
                        show_board(board_state, point_y, point_x)
                        show_game_over if game_over
                        show_game_win  if game_win
                end

                def clear_screen
                        print "\e[2J\e[H"
                end
        end
end

class GamePlay
        attr_accessor :board_state, :game_over, :game_win, :point_x, :point_y
        SCAN_DIRECTION = [[0, -1], [0, 1], [1, 0], [-1, 0]]

        def initialize
                @board_state = BoardState.new
                restart
        end

        def restart
                @board_state.reset
                @board_state.generate_mines_reservoir(40)
                @game_over = false
                @game_win  = false
                @point_x   = 0
                @point_y   = 0
        end

        def toggle_flag(y, x)
                return unless @board_state.is_valid?(y, x)

                cell = @board_state.board[y][x]
                return if cell.if_open

                cell.if_flagged = !cell.if_flagged
                @board_state.rest_mines += cell.if_flagged ? -1 : 1
        end

        def move_cursor(delta_y, delta_x)
                @point_y = (@point_y + delta_y).clamp(0, 15)
                @point_x = (@point_x + delta_x).clamp(0, 15)
        end

        def read_key
                $stdin.raw { |input| input.getc }
        end

        def check_win?
                return if @game_over

                opened = 0
                16.times do |row|
                        16.times do |column|
                                opened += 1 if @board_state.board[row][column].if_open
                        end
                end

                @game_win = true if opened == 16 * 16 - @board_state.total_mines
        end

        def open_grid(y, x)
                return unless @board_state.is_valid?(y, x)

                cell = @board_state.board[y][x]
                return if cell.if_open || cell.if_flagged

                cell.if_open = true
                if cell.has_mine
                        @game_over = true

                        16.times do |row|
                                16.times do |column|
                                        @board_state.board[row][column].if_open = true
                                end
                        end

                        return
                end

                return if cell.mines_around > 0

                SCAN_DIRECTION.each do |delta_y, delta_x|
                        open_grid(y + delta_y, x + delta_x)
                end
        end

        def run
                loop do
                        GameRenderer.show_ui(@board_state, @game_over, @game_win, @point_y, @point_x)

                        case read_key
                                when 'w' then move_cursor(-1, 0)
                                when 's' then move_cursor(1, 0)
                                when 'a' then move_cursor(0, -1)
                                when 'd' then move_cursor(0, 1)
                                when 'j'
                                        unless @game_over || @game_win
                                                open_grid(@point_y, @point_x)
                                                check_win?
                                        end
                                when 'f' then toggle_flag(@point_y, @point_x) unless @game_over || @game_win
                                when 'r' then restart
                                when 'q', "\u0003" then break
                                else next
                        end
                end
        end
end

GamePlay.new.run