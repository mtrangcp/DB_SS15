/*
====================================================================
dự án: mini social network (database centric)
mục tiêu: luyện tập trigger, transaction, stored procedure
====================================================================
*/

-- 1. khởi tạo cơ sở dữ liệu
drop database if exists minisocialnetwork;
create database minisocialnetwork;
use minisocialnetwork;

-- =================================================================
-- 2. tạo các bảng (tables)
-- =================================================================

-- 2.1. bảng users
create table users (
    user_id int primary key auto_increment,
    username varchar(50) unique not null,
    password varchar(255) not null,
    email varchar(100) unique not null,
    created_at datetime default current_timestamp
);

-- 2.2. bảng posts
create table posts (
    post_id int primary key auto_increment,
    user_id int not null,
    content text not null,
    like_count int default 0, 
    created_at datetime default current_timestamp,
    foreign key (user_id) references users(user_id) on delete cascade
);

-- 2.3. bảng comments
create table comments (
    comment_id int primary key auto_increment,
    post_id int not null,
    user_id int not null,
    content text not null,
    created_at datetime default current_timestamp,
    foreign key (post_id) references posts(post_id) on delete cascade,
    foreign key (user_id) references users(user_id) on delete cascade
);

-- 2.4. bảng likes
create table likes (
    user_id int not null,
    post_id int not null,
    created_at datetime default current_timestamp,
    primary key (user_id, post_id),
    foreign key (user_id) references users(user_id) on delete cascade,
    foreign key (post_id) references posts(post_id) on delete cascade
);

-- 2.5. bảng friends
create table friends (
    user_id int not null,
    friend_id int not null,
    status varchar(20) check (status in ('pending', 'accepted')) default 'pending',
    created_at datetime default current_timestamp,
    primary key (user_id, friend_id),
    foreign key (user_id) references users(user_id) on delete cascade,
    foreign key (friend_id) references users(user_id) on delete cascade
);

-- 2.6. bảng log (hỗ trợ bài 1, 2)
create table activity_log (
    log_id int primary key auto_increment,
    user_id int,
    action varchar(100),
    target_id int,
    log_time datetime default current_timestamp
);

-- =================================================================
-- 3. thực hiện các bài tập (1-8)
-- =================================================================

-- -----------------------------------------------------------------
-- bài 1: đăng ký thành viên
-- -----------------------------------------------------------------
delimiter //
create trigger trg_after_user_register
after insert on users
for each row
begin
    insert into activity_log(user_id, action, target_id) 
    values (new.user_id, 'register_account', new.user_id);
end //

create procedure sp_register_user(
    in p_username varchar(50), 
    in p_password varchar(255), 
    in p_email varchar(100)
)
begin
    if exists (select 1 from users where username = p_username or email = p_email) then
        signal sqlstate '45000' set message_text = 'lỗi: username hoặc email đã tồn tại!';
    else
        insert into users(username, password, email) values (p_username, p_password, p_email);
    end if;
end //
delimiter ;

-- -----------------------------------------------------------------
-- bài 2: đăng bài viết
-- -----------------------------------------------------------------
delimiter //
create trigger trg_after_post_create
after insert on posts
for each row
begin
    insert into activity_log(user_id, action, target_id) 
    values (new.user_id, 'create_post', new.post_id);
end //

create procedure sp_create_post(in p_user_id int, in p_content text)
begin
    if p_content is null or trim(p_content) = '' then
        signal sqlstate '45000' set message_text = 'lỗi: nội dung bài viết không được để trống!';
    else
        insert into posts(user_id, content) values (p_user_id, p_content);
    end if;
end //
delimiter ;

-- -----------------------------------------------------------------
-- bài 3: thích bài viết
-- -----------------------------------------------------------------
delimiter //
create trigger trg_after_like_insert
after insert on likes
for each row
begin
    update posts set like_count = like_count + 1 where post_id = new.post_id;
    insert into activity_log(user_id, action, target_id) values (new.user_id, 'like_post', new.post_id);
end //

create trigger trg_after_like_delete
after delete on likes
for each row
begin
    update posts set like_count = like_count - 1 where post_id = old.post_id;
    insert into activity_log(user_id, action, target_id) values (old.user_id, 'unlike_post', old.post_id);
end //
delimiter ;

-- -----------------------------------------------------------------
-- bài 4: gửi lời mời kết bạn
-- -----------------------------------------------------------------
delimiter //
create procedure sp_send_friend_request(in p_sender_id int, in p_receiver_id int)
begin
    if p_sender_id = p_receiver_id then
        signal sqlstate '45000' set message_text = 'lỗi: không thể tự kết bạn!';
    elseif exists (select 1 from friends where user_id = p_sender_id and friend_id = p_receiver_id) then
        signal sqlstate '45000' set message_text = 'lỗi: lời mời đã tồn tại!';
    else
        insert into friends(user_id, friend_id, status) values (p_sender_id, p_receiver_id, 'pending');
    end if;
end //
delimiter ;

-- -----------------------------------------------------------------
-- bài 5 & 6: chấp nhận & quản lý bạn bè
-- -----------------------------------------------------------------
delimiter //
create procedure sp_accept_friend_request(in p_sender_id int, in p_receiver_id int)
begin
    declare exit handler for sqlexception 
    begin
        rollback;
        signal sqlstate '45000' set message_text = 'giao dịch thất bại! đã rollback.';
    end;

    start transaction;
        update friends set status = 'accepted' 
        where user_id = p_sender_id and friend_id = p_receiver_id;

        if not exists (select 1 from friends where user_id = p_receiver_id and friend_id = p_sender_id) then
            insert into friends(user_id, friend_id, status) values (p_receiver_id, p_sender_id, 'accepted');
        else
            update friends set status = 'accepted' where user_id = p_receiver_id and friend_id = p_sender_id;
        end if;
    commit;
end //
delimiter ;

-- -----------------------------------------------------------------
-- bài 7: quản lý xóa bài viết
-- -----------------------------------------------------------------
delimiter //
create procedure sp_delete_post(in p_post_id int, in p_user_id int)
begin
    if not exists (select 1 from posts where post_id = p_post_id and user_id = p_user_id) then
        signal sqlstate '45000' set message_text = 'lỗi: bạn không có quyền xóa bài này!';
    else
        start transaction;
            delete from posts where post_id = p_post_id;
        commit;
    end if;
end //
delimiter ;

-- -----------------------------------------------------------------
-- bài 8: quản lý xóa tài khoản người dùng
-- -----------------------------------------------------------------
delimiter //
create procedure sp_delete_user(in p_user_id int)
begin
    declare exit handler for sqlexception 
    begin
        rollback;
        signal sqlstate '45000' set message_text = 'lỗi khi xóa tài khoản!';
    end;

    start transaction;
        delete from users where user_id = p_user_id;
    commit;
end //
delimiter ;

-- =================================================================
-- 4. kiểm tra và demo (test cases)
-- =================================================================

-- test bài 1: đăng ký
call sp_register_user('minh_an', 'pass123', 'an@gmail.com');
call sp_register_user('bao_ngoc', 'pass456', 'ngoc@gmail.com');
call sp_register_user('cao_cuong', 'pass789', 'cuong@gmail.com');
select * from users;
select * from activity_log;

-- test bài 2: đăng bài
call sp_create_post(1, 'chào cả nhà, mình là an!');
call sp_create_post(2, 'hôm nay trời đẹp quá!');
select * from posts;

-- test bài 3: thích bài viết
insert into likes(user_id, post_id) values (2, 1);
select post_id, like_count from posts where post_id = 1;

-- test bài 4 & 5: kết bạn
call sp_send_friend_request(1, 2);
call sp_accept_friend_request(1, 2);
select * from friends;

-- test bài 7 & 8: xóa bài và user
call sp_delete_post(2, 2); -- ngọc xóa bài của chính mình
call sp_delete_user(3); -- xóa tài khoản cường
select * from users;
select * from posts;



