# SPDX-FileCopyrightText: Copyright (c) 2025-2026 NVIDIA CORPORATION & AFFILIATES. All rights reserved.
# SPDX-License-Identifier: Apache-2.0
#
# Licensed under the Apache License, Version 2.0 (the "License");
# you may not use this file except in compliance with the License.
# You may obtain a copy of the License at
#
# http://www.apache.org/licenses/LICENSE-2.0
#
# Unless required by applicable law or agreed to in writing, software
# distributed under the License is distributed on an "AS IS" BASIS,
# WITHOUT WARRANTIES OR CONDITIONS OF ANY KIND, either express or implied.
# See the License for the specific language governing permissions and
# limitations under the License.

CC=g++
CFLAGS=-std=c++14 -g -O2
APPS=media_converter
LFLAGS=

media_converter_OBJS=media_converter.o

all: $(APPS)

%.o: %.cpp
	$(CC) -o $@ $(CFLAGS) -c $<

media_converter: $(media_converter_OBJS)
	$(CC) -o $@ $(LFLAGS) $^

clean:
	@echo cleaning apps
	@rm -f $(APPS)

cleanall: clean
	@echo cleaning obj files
	@rm -f *.o
